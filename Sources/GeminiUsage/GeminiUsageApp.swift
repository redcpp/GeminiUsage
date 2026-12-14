import AppKit
import Foundation
import SwiftUI

@MainActor
final class GeminiUsageAppDelegate: NSObject, NSApplicationDelegate {
    private var store: UsageStore?
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let usageStore = UsageStore()
        self.store = usageStore
        self.statusBarController = StatusBarController(store: usageStore)
        usageStore.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.stop()
    }
}

@main
struct GeminiUsageMain {
    static func main() {
        if let idx = CommandLine.arguments.firstIndex(of: "--render-readme-assets"),
           idx + 1 < CommandLine.arguments.count {
            renderReadmeAssets(outputPath: CommandLine.arguments[idx + 1])
            return
        }

        if CommandLine.arguments.contains("--smoke-test") {
            runHeadlessSmokeTest(live: CommandLine.arguments.contains("--live"))
            return
        }

        let app = NSApplication.shared
        let delegate = GeminiUsageAppDelegate()
        app.delegate = delegate
        app.run()
    }

    @MainActor
    private static func renderSwiftUIPopoverPNG(store: UsageStore, to url: URL) throws {
        let view = PopoverContentView(store: store)
            .background(Color(red: 0.11, green: 0.11, blue: 0.125))
            .environment(\.colorScheme, .dark)
        let hostingView = NSHostingView(rootView: view)
        hostingView.appearance = NSAppearance(named: .darkAqua)
        let fitting = hostingView.fittingSize
        let size = NSSize(width: max(302, fitting.width), height: max(180, fitting.height))
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        let pxW = Int(size.width * scale)
        let pxH = Int(size.height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        rep.size = size
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        if let pngData = rep.representation(using: .png, properties: [:]) {
            try pngData.write(to: url, options: .atomic)
        }
    }

    private static func runHeadlessSmokeTest(live: Bool) {
        _ = NSApplication.shared
        var finished = false
        Task { @MainActor in
            let outputDir = URL(fileURLWithPath: "/tmp/gemini-usage-previews", isDirectory: true)
            try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

            let sampleWeekly = QuotaBucket(
                id: "gemini-weekly",
                name: "Weekly Limit Remaining",
                window: "weekly",
                remainingFraction: 0.855,
                resetTime: ISO8601DateFormatter().string(from: Date().addingTimeInterval(6 * 24 * 3600))
            )
            let sampleCritical = QuotaBucket(
                id: "gemini-weekly",
                name: "Weekly Limit Remaining",
                window: "weekly",
                remainingFraction: 0.02,
                resetTime: ISO8601DateFormatter().string(from: Date().addingTimeInterval(13 * 3600))
            )
            let sampleWarning = QuotaBucket(
                id: "gemini-5h",
                name: "Five Hour Limit Remaining",
                window: "5h",
                remainingFraction: 0.22,
                resetTime: ISO8601DateFormatter().string(from: Date().addingTimeInterval(2 * 3600 + 25 * 60))
            )

            var prefs = AppPreferences()
            let imgHealthy = StatusIconRenderer.renderStatusImage(
                primaryBucket: sampleWeekly,
                secondaryBucket: sampleWarning,
                preferences: prefs,
                isDarkMenuBar: true
            )
            try? StatusIconRenderer.savePNGPreview(
                image: imgHealthy,
                to: outputDir.appendingPathComponent("menubar_healthy_week.png")
            )

            let imgCritical = StatusIconRenderer.renderStatusImage(
                primaryBucket: sampleCritical,
                secondaryBucket: sampleWarning,
                preferences: prefs,
                isDarkMenuBar: true
            )
            try? StatusIconRenderer.savePNGPreview(
                image: imgCritical,
                to: outputDir.appendingPathComponent("menubar_critical_week.png")
            )

            prefs.menuBarMetric = .dual
            let imgDual = StatusIconRenderer.renderStatusImage(
                primaryBucket: sampleWarning,
                secondaryBucket: sampleWeekly,
                preferences: prefs,
                isDarkMenuBar: true
            )
            try? StatusIconRenderer.savePNGPreview(
                image: imgDual,
                to: outputDir.appendingPathComponent("menubar_dual.png")
            )

            // Preview 4 sweet-spot pacing scenarios on dark menu bar:
            // 1) Near sweet spot (17% used, 14% elapsed)
            // 2) Well below sweet spot (19% used, 62% elapsed)
            // 3) Ahead of sweet spot / Warning (72% used, 40% elapsed)
            // 4) Critical (95% used, 82% elapsed)
            let nowRef = Date()
            let bNear = QuotaBucket(
                id: "w1", name: "Weekly", window: "weekly", remainingFraction: 0.83,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.86))
            )
            let bBelow = QuotaBucket(
                id: "s1", name: "5h", window: "5h", remainingFraction: 0.81,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(5 * 3600 * 0.38))
            )
            let bAhead = QuotaBucket(
                id: "w2", name: "Weekly", window: "weekly", remainingFraction: 0.28,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.60))
            )
            let bCrit = QuotaBucket(
                id: "w3", name: "Weekly", window: "weekly", remainingFraction: 0.05,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.18))
            )
            let scenarios = [bNear, bBelow, bAhead, bCrit]
            let stripSize = NSSize(width: 224, height: 36)
            let stripImage = NSImage(size: stripSize, flipped: false) { rect in
                NSColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 1.0).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
                for (idx, bucket) in scenarios.enumerated() {
                    let p = AppPreferences()
                    let icon = StatusIconRenderer.renderStatusImage(
                        primaryBucket: bucket,
                        secondaryBucket: nil,
                        preferences: p,
                        isDarkMenuBar: true,
                        now: nowRef
                    )
                    icon.draw(in: NSRect(x: CGFloat(12 + idx * 52), y: 7, width: icon.size.width, height: icon.size.height))
                }
                return true
            }
            try? StatusIconRenderer.savePNGPreview(
                image: stripImage,
                to: outputDir.appendingPathComponent("menubar_strip_dark.png")
            )

            let store = UsageStore()
            if live {
                await store.refreshAll(forceQuota: true)
            }
            try? renderSwiftUIPopoverPNG(
                store: store,
                to: outputDir.appendingPathComponent("popover_preview.png")
            )

            let resolvedAgy = store.resolvedAgyPath
            let wPct = store.snapshot?.geminiWeeklyBucket?.usedPercentInt ?? -1
            let sPct = store.snapshot?.geminiFiveHourBucket?.usedPercentInt ?? -1
            print("SMOKE_TEST_OK agy=\(resolvedAgy) weeklyUsed=\(wPct)% sessionUsed=\(sPct)% weeklyTurns=\(store.telemetry.weeklyTurns) desktopTurns=\(store.telemetry.desktopWeeklyTurns) cliTurns=\(store.telemetry.cliWeeklyTurns)")
            finished = true
        }
        while !finished {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        }
    }

    private static func renderReadmeAssets(outputPath: String) {
        _ = NSApplication.shared
        var finished = false
        Task { @MainActor in
            let outDir = URL(fileURLWithPath: outputPath, isDirectory: true)
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

            let demoStore = UsageStore()
            demoStore.preferences = AppPreferences()
            demoStore.applySyntheticDemoState()

            try? renderSwiftUIPopoverPNG(
                store: demoStore,
                to: outDir.appendingPathComponent("popover-preview.png")
            )

            let nowRef = demoStore.now
            let bHealthy = QuotaBucket(
                id: "w1", name: "Weekly", window: "weekly", remainingFraction: 0.62,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.55))
            )
            let bWarning = QuotaBucket(
                id: "w2", name: "Weekly", window: "weekly", remainingFraction: 0.28,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.60))
            )
            let bCritical = QuotaBucket(
                id: "w3", name: "Weekly", window: "weekly", remainingFraction: 0.06,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(7 * 24 * 3600 * 0.16))
            )
            let bSession = QuotaBucket(
                id: "s1", name: "5h", window: "5h", remainingFraction: 0.76,
                resetTime: ISO8601DateFormatter().string(from: nowRef.addingTimeInterval(5 * 3600 * 0.45))
            )

            let stripSize = NSSize(width: 268, height: 38)
            let stripImage = NSImage(size: stripSize, flipped: false) { rect in
                NSColor(srgbRed: 0.07, green: 0.07, blue: 0.09, alpha: 1.0).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
                NSColor.white.withAlphaComponent(0.10).setStroke()
                let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
                border.lineWidth = 1.0
                border.stroke()

                let pDefault = AppPreferences()
                let i1 = StatusIconRenderer.renderStatusImage(primaryBucket: bHealthy, secondaryBucket: nil, preferences: pDefault, isDarkMenuBar: true, now: nowRef)
                let i2 = StatusIconRenderer.renderStatusImage(primaryBucket: bWarning, secondaryBucket: nil, preferences: pDefault, isDarkMenuBar: true, now: nowRef)
                let i3 = StatusIconRenderer.renderStatusImage(primaryBucket: bCritical, secondaryBucket: nil, preferences: pDefault, isDarkMenuBar: true, now: nowRef)
                var pDual = AppPreferences()
                pDual.menuBarMetric = .dual
                let i4 = StatusIconRenderer.renderStatusImage(primaryBucket: bSession, secondaryBucket: bHealthy, preferences: pDual, isDarkMenuBar: true, now: nowRef)

                i1.draw(in: NSRect(x: 14, y: 8, width: i1.size.width, height: i1.size.height))
                i2.draw(in: NSRect(x: 64, y: 8, width: i2.size.width, height: i2.size.height))
                i3.draw(in: NSRect(x: 114, y: 8, width: i3.size.width, height: i3.size.height))
                i4.draw(in: NSRect(x: 176, y: 8, width: i4.size.width, height: i4.size.height))
                return true
            }

            try? StatusIconRenderer.savePNGPreview(
                image: stripImage,
                to: outDir.appendingPathComponent("menubar-preview.png")
            )

            print("README_ASSETS_OK dir=\(outDir.path)")
            finished = true
        }
        while !finished {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        }
    }
}
