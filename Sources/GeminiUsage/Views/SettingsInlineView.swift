import AppKit
import SwiftUI

public struct SettingsInlineView: View {
    @Binding public var preferences: AppPreferences
    public let launchAtLogin: Bool
    public let resolvedAgyPath: String
    public let onToggleLaunchAtLogin: (Bool) -> Void
    public let onDone: () -> Void
    public let onQuit: () -> Void

    private var isQuitHovered = State<Bool>(initialValue: false)

    private let cardSurfaceFill = Color.white.opacity(0.055)
    private let cardHairline = Color.white.opacity(0.095)
    private let dividerColor = Color.white.opacity(0.065)
    private let primaryText = Color.white.opacity(0.92)
    private let secondaryText = Color.white.opacity(0.52)
    private let healthyGreen = Color(red: 0.188, green: 0.820, blue: 0.345)
    private let criticalRed = Color(red: 1.000, green: 0.271, blue: 0.227)

    private let refreshOptions: [Int] = [3, 5, 10, 15]

    public init(
        preferences: Binding<AppPreferences>,
        launchAtLogin: Bool,
        resolvedAgyPath: String,
        onToggleLaunchAtLogin: @escaping (Bool) -> Void,
        onDone: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self._preferences = preferences
        self.launchAtLogin = launchAtLogin
        self.resolvedAgyPath = resolvedAgyPath
        self.onToggleLaunchAtLogin = onToggleLaunchAtLogin
        self.onDone = onDone
        self.onQuit = onQuit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 7.5) {
            topBar
            displayPreferencesCard
            togglesCard
            complianceFooterCard
            quitButton
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            Text("Preferences")
                .font(.system(size: 12, weight: .semibold))
                .tracking(-0.1)
                .foregroundStyle(primaryText)

            Spacer()

            Button("Done", action: onDone)
                .buttonStyle(.plain)
                .focusable(false)
                .focusEffectDisabled()
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(red: 0.345, green: 0.545, blue: 1.0))
        }
        .padding(.horizontal, 2)
    }

    private var displayPreferencesCard: some View {
        VStack(spacing: 0) {
            settingsRow(title: "Menu Bar") {
                Picker("", selection: $preferences.menuBarMetric) {
                    ForEach(MenuBarMetricChoice.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(maxWidth: 150, alignment: .trailing)
            }

            rowDivider

            settingsRow(title: "Label") {
                Picker("", selection: $preferences.menuBarLabel) {
                    ForEach(MenuBarLabelPreset.allCases) { preset in
                        Text(preset.menuTitle).tag(preset)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(maxWidth: 150, alignment: .trailing)
            }

            rowDivider

            settingsRow(title: "Icon Style") {
                Picker("", selection: $preferences.menuBarStyle) {
                    ForEach(MenuBarVisualStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(maxWidth: 150, alignment: .trailing)
            }

            rowDivider

            settingsRow(title: "Display") {
                percentageModeToggle
            }

            rowDivider

            settingsRow(title: "Refresh") {
                Picker("", selection: $preferences.refreshIntervalMinutes) {
                    ForEach(refreshOptions, id: \.self) { minutes in
                        Text("\(minutes) min").tag(minutes)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(maxWidth: 90, alignment: .trailing)
            }
        }
        .background(cardSurface)
    }

    private var percentageModeToggle: some View {
        HStack(spacing: 2) {
            ForEach(PercentageDisplayMode.allCases) { mode in
                let isSelected = preferences.percentageMode == mode
                let label = mode == .used ? "% Used" : "% Left"

                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        preferences.percentageMode = mode
                    }
                } label: {
                    Text(label)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isSelected ? primaryText : secondaryText)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.14) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .focusable(false)
                .focusEffectDisabled()
            }
        }
        .padding(1.5)
        .background(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(Color.black.opacity(0.25))
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                )
        )
    }

    private var togglesCard: some View {
        VStack(spacing: 0) {
            toggleRow(
                title: "Claude & GPT Quota",
                isOn: $preferences.showThirdPartyPool
            )

            rowDivider

            toggleRow(
                title: "Local Activity Card",
                isOn: $preferences.showLocalTelemetry
            )

            rowDivider

            toggleRow(
                title: "Launch at Login",
                isOn: Binding(
                    get: { launchAtLogin },
                    set: { onToggleLaunchAtLogin($0) }
                )
            )
        }
        .background(cardSurface)
    }

    private var complianceFooterCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(healthyGreen)

                Text("100% Local · Official agy CLI · No OAuth scraping")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            HStack(spacing: 6) {
                Text(resolvedAgyPath)
                    .font(.system(size: 9, weight: .regular).monospaced())
                    .foregroundStyle(secondaryText.opacity(0.82))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                if !preferences.customAgyPath.isEmpty {
                    Button("Auto") {
                        preferences.customAgyPath = ""
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .focusEffectDisabled()
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(secondaryText)
                }

                Button("Locate…") {
                    chooseCustomAgyBinary()
                }
                .buttonStyle(.plain)
                .focusable(false)
                .focusEffectDisabled()
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color(red: 0.345, green: 0.545, blue: 1.0))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7.5)
        .background(cardSurface)
    }

    private var quitButton: some View {
        Button(action: onQuit) {
            HStack {
                Text("Quit Gemini Usage")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(criticalRed)

                Spacer()

                Text("⌘Q")
                    .font(.system(size: 10, weight: .regular).monospaced())
                    .foregroundStyle(secondaryText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(isQuitHovered.wrappedValue ? criticalRed.opacity(0.12) : cardSurfaceFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(
                                isQuitHovered.wrappedValue ? criticalRed.opacity(0.28) : cardHairline,
                                lineWidth: 0.5
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
        .keyboardShortcut("q", modifiers: .command)
        .onHover { hovering in
            isQuitHovered.wrappedValue = hovering
        }
    }

    private func settingsRow<Content: View>(
        title: String,
        @ViewBuilder control: () -> Content
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(primaryText)
                .lineLimit(1)

            Spacer(minLength: 4)

            control()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(primaryText)
                .lineLimit(1)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(dividerColor)
            .frame(height: 0.5)
            .padding(.horizontal, 9)
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
            .fill(cardSurfaceFill)
            .overlay(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .strokeBorder(cardHairline, lineWidth: 0.5)
            )
    }

    private func chooseCustomAgyBinary() {
        let panel = NSOpenPanel()
        panel.title = "Locate Official agy CLI Binary"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            preferences.customAgyPath = url.path
        }
    }
}
