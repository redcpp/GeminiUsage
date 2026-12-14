import AppKit
import SwiftUI

@MainActor
public final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let store: UsageStore
    private var appearanceObservation: NSKeyValueObservation?
    private var globalClickMonitor: Any?

    public init(store: UsageStore) {
        self.store = store
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        configurePopover()
        configureStatusButton()

        store.onVisualStateChanged = { [weak self] in
            self?.updateStatusIcon()
        }

        updateStatusIcon()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        let hostingController = NSHostingController(rootView: PopoverContentView(store: store))
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusButtonClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly

        appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.updateStatusIcon()
            }
        }
    }

    public func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        let image = StatusIconRenderer.renderStatusImage(
            primaryBucket: store.primaryMenuBarBucket,
            secondaryBucket: store.secondaryMenuBarBucket,
            preferences: store.preferences,
            isDarkMenuBar: isDark,
            now: store.now
        )
        button.image = image

        if let weekly = store.snapshot?.geminiWeeklyBucket,
           let fiveHour = store.snapshot?.geminiFiveHourBucket {
            let wPace = weekly.elapsedWindowFraction(relativeTo: store.now).map { " (pace \(Int(($0 * 100).rounded()))%)" } ?? ""
            let sPace = fiveHour.elapsedWindowFraction(relativeTo: store.now).map { " (pace \(Int(($0 * 100).rounded()))%)" } ?? ""
            button.toolTip = "Gemini Usage — Week: \(weekly.usedPercentInt)% Used\(wPace) · 5h: \(fiveHour.usedPercentInt)% Used\(sPace)"
        } else {
            button.toolTip = "Gemini Usage — Local Quota Monitor"
        }
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showQuickContextMenu(from: sender)
            return
        }
        togglePopover(from: sender)
    }

    private func togglePopover(from button: NSStatusBarButton) {
        if popover.isShown {
            closePopover()
        } else {
            if let hostingView = popover.contentViewController?.view {
                hostingView.layoutSubtreeIfNeeded()
                let fitting = hostingView.fittingSize
                if fitting.width > 0 && fitting.height > 0 {
                    popover.contentSize = fitting
                }
            }
            // NSStatusBarButton (NSButton/NSControl) has isFlipped == true,
            // so .maxY is the bottom edge of the menu bar (opening downward!).
            let bottomEdge: NSRectEdge = button.isFlipped ? .maxY : .minY
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: bottomEdge)
            NSApp.activate(ignoringOtherApps: true)
            if let popoverWindow = popover.contentViewController?.view.window {
                popoverWindow.initialFirstResponder = nil
                popoverWindow.makeKey()
                popoverWindow.makeFirstResponder(nil)
            }
            DispatchQueue.main.async { [weak self] in
                self?.popover.contentViewController?.view.window?.makeFirstResponder(nil)
            }

            globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { [weak self] _ in
                self?.closePopover()
            }
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    private func showQuickContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()

        let refreshItem = NSMenuItem(
            title: "Refresh Usage Now",
            action: #selector(triggerManualRefresh),
            keyEquivalent: "r"
        )
        refreshItem.target = self
        menu.addItem(refreshItem)

        let awakeTitle = store.keepAwake.isKeepingAwake
            ? "Disable Keep Mac Awake"
            : "Enable Keep Mac Awake"
        let awakeItem = NSMenuItem(
            title: awakeTitle,
            action: #selector(toggleKeepAwakeAction),
            keyEquivalent: ""
        )
        awakeItem.target = self
        menu.addItem(awakeItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Gemini Usage",
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func triggerManualRefresh() {
        Task {
            await store.refreshAll(forceQuota: true)
        }
    }

    @objc private func toggleKeepAwakeAction() {
        store.keepAwake.toggleKeepAwake()
    }

    @objc private func quitApplication() {
        NSApplication.shared.terminate(nil)
    }
}
