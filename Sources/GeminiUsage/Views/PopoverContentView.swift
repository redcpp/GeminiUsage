import AppKit
import SwiftUI

public struct PopoverContentView: View {
    @ObservedObject public var store: UsageStore
    private var showingSettings = State<Bool>(initialValue: false)

    public init(store: UsageStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerSection

            Rectangle()
                .fill(Color.white.opacity(0.085))
                .frame(height: 0.5)
                .padding(.horizontal, 11)

            if showingSettings.wrappedValue {
                SettingsInlineView(
                    preferences: $store.preferences,
                    launchAtLogin: store.keepAwake.launchAtLoginEnabled,
                    resolvedAgyPath: store.resolvedAgyPath,
                    onToggleLaunchAtLogin: { enabled in
                        store.keepAwake.setLaunchAtLogin(enabled)
                    },
                    onDone: {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            showingSettings.wrappedValue = false
                        }
                    },
                    onQuit: {
                        NSApplication.shared.terminate(nil)
                    }
                )
                .padding(11)
            } else {
                dashboardCardsSection
                    .padding(11)
            }
        }
        .frame(width: 302)
        .background(
            ZStack {
                PopoverVibrancyBackground()
                Color(red: 0.09, green: 0.09, blue: 0.105).opacity(0.58)
            }
        )
        .preferredColorScheme(.dark)
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Gemini Usage")
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.15)
                        .foregroundStyle(Color.white.opacity(0.95))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    showQuickMetricMenu()
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: statusDotColor.opacity(0.5), radius: 2.5)

                    Text(store.statusSubtitle)
                        .font(.system(size: 10.5, weight: .regular))
                        .tracking(-0.05)
                        .foregroundStyle(Color.white.opacity(0.56))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 2) {
                HeaderIconButton(
                    systemName: store.keepAwake.isKeepingAwake ? "cup.and.saucer.fill" : "cup.and.saucer",
                    isActive: store.keepAwake.isKeepingAwake,
                    activeColor: Color(red: 1.0, green: 0.624, blue: 0.039),
                    tooltip: store.keepAwake.isKeepingAwake
                        ? "Keep Mac Awake: Active (click to disable)"
                        : "Keep Mac Awake while agents run"
                ) {
                    store.keepAwake.toggleKeepAwake()
                }

                HeaderIconButton(
                    systemName: "arrow.clockwise",
                    isActive: false,
                    isSpinning: store.isRefreshing,
                    tooltip: "Refresh official quota & local transcripts"
                ) {
                    Task {
                        await store.refreshAll(forceQuota: true)
                    }
                }

                HeaderIconButton(
                    systemName: "gearshape.fill",
                    isActive: showingSettings.wrappedValue,
                    activeColor: Color.white,
                    tooltip: "Preferences"
                ) {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showingSettings.wrappedValue.toggle()
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8.5)
    }

    @ViewBuilder
    private var dashboardCardsSection: some View {
        VStack(spacing: 7.5) {
            if let snapshot = store.snapshot {
                if let weekly = snapshot.geminiWeeklyBucket {
                    QuotaCardView(
                        title: "All models",
                        bucket: weekly,
                        percentageMode: store.preferences.percentageMode,
                        now: store.now
                    )
                }

                if let fiveHour = snapshot.geminiFiveHourBucket {
                    QuotaCardView(
                        title: "Session",
                        bucket: fiveHour,
                        percentageMode: store.preferences.percentageMode,
                        now: store.now
                    )
                }

                if let thirdPartyBucket = activeThirdPartyBucket(from: snapshot) {
                    QuotaCardView(
                        title: "Claude & GPT",
                        bucket: thirdPartyBucket,
                        percentageMode: store.preferences.percentageMode,
                        now: store.now
                    )
                }
            } else if store.isRefreshing {
                loadingPlaceholderCard
            }

            if let errorMessage = store.lastError {
                errorBanner(message: errorMessage)
            }

            if store.preferences.showLocalTelemetry {
                LocalTelemetryCardView(telemetry: store.telemetry)
            }
        }
    }

    private func activeThirdPartyBucket(from snapshot: QuotaSnapshot) -> QuotaBucket? {
        let weekly = snapshot.thirdPartyWeeklyBucket
        let fiveHour = snapshot.thirdPartyFiveHourBucket
        let best: QuotaBucket?
        if let w = weekly, let f = fiveHour {
            best = f.usedFraction > w.usedFraction ? f : w
        } else {
            best = weekly ?? fiveHour
        }
        guard let candidate = best else { return nil }
        if store.preferences.showThirdPartyPool || candidate.usedFraction > 0.005 {
            return candidate
        }
        return nil
    }

    private var loadingPlaceholderCard: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Syncing official quota…")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.62))
            Spacer()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .fill(Color.white.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )
        )
    }

    private func errorBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(Color(red: 1.0, green: 0.624, blue: 0.039))

            Text(message)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.76))
                .lineLimit(3)

            Spacer(minLength: 4)

            Button("Retry") {
                Task { await store.refreshAll(forceQuota: true) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color(red: 0.188, green: 0.820, blue: 0.345))
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(red: 0.20, green: 0.15, blue: 0.11).opacity(0.75))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color(red: 1.0, green: 0.624, blue: 0.039).opacity(0.35), lineWidth: 0.5)
                )
        )
    }

    private var statusDotColor: Color {
        if store.lastError != nil && store.snapshot == nil {
            return Color(red: 1.0, green: 0.271, blue: 0.227)
        }
        if store.isRefreshing {
            return Color(red: 1.0, green: 0.624, blue: 0.039)
        }
        return Color(red: 0.188, green: 0.820, blue: 0.345)
    }

    private func showQuickMetricMenu() {
        let menu = NSMenu()
        let metricHeader = NSMenuItem(title: "Status Bar Metric", action: nil, keyEquivalent: "")
        metricHeader.isEnabled = false
        menu.addItem(metricHeader)

        for choice in MenuBarMetricChoice.allCases {
            let item = BlockMenuItem(title: choice.title) {
                store.preferences.menuBarMetric = choice
            }
            item.state = (store.preferences.menuBarMetric == choice) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let labelHeader = NSMenuItem(title: "Menu Bar Label", action: nil, keyEquivalent: "")
        labelHeader.isEnabled = false
        menu.addItem(labelHeader)

        for preset in MenuBarLabelPreset.allCases {
            let item = BlockMenuItem(title: preset.menuTitle) {
                store.preferences.menuBarLabel = preset
            }
            item.state = (store.preferences.menuBarLabel == preset) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        for mode in PercentageDisplayMode.allCases {
            let title = mode == .used ? "Show % Used" : "Show % Left"
            let item = BlockMenuItem(title: title) {
                store.preferences.percentageMode = mode
            }
            item.state = (store.preferences.percentageMode == mode) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(BlockMenuItem(title: "Quit Gemini Usage") {
            NSApplication.shared.terminate(nil)
        })

        if let event = NSApp.currentEvent {
            NSMenu.popUpContextMenu(menu, with: event, for: NSApp.keyWindow?.contentView ?? NSView())
        }
    }
}

private struct PopoverVibrancyBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private final class BlockMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        self.target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func invoke() {
        handler()
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    var activeColor: Color = .white
    var isSpinning: Bool = false
    let tooltip: String
    let action: () -> Void

    private var isHovered = State<Bool>(initialValue: false)

    init(
        systemName: String,
        isActive: Bool,
        activeColor: Color = .white,
        isSpinning: Bool = false,
        tooltip: String,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.isActive = isActive
        self.activeColor = activeColor
        self.isSpinning = isSpinning
        self.tooltip = tooltip
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(
                    isActive
                        ? activeColor
                        : (isHovered.wrappedValue ? Color.white.opacity(0.92) : Color.white.opacity(0.58))
                )
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(
                    isSpinning
                        ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                        : .default,
                    value: isSpinning
                )
                .frame(width: 23, height: 23)
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(
                            isActive
                                ? activeColor.opacity(0.15)
                                : (isHovered.wrappedValue ? Color.white.opacity(0.08) : Color.clear)
                        )
                )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
        .help(tooltip)
        .onHover { hovering in
            isHovered.wrappedValue = hovering
        }
    }
}
