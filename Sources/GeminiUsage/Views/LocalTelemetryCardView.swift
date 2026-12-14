import SwiftUI

public struct LocalTelemetryCardView: View {
    public let telemetry: LocalTelemetrySummary

    private let cardSurfaceFill = Color.white.opacity(0.055)
    private let cardHairline = Color.white.opacity(0.095)
    private let primaryText = Color.white.opacity(0.92)
    private let secondaryText = Color.white.opacity(0.50)
    private let badgeText = Color.white.opacity(0.68)
    private let badgeBackground = Color.white.opacity(0.085)

    private let googleBlue = Color(red: 0.345, green: 0.545, blue: 1.000)   // Carbon
    private let geminiTeal = Color(red: 0.176, green: 0.831, blue: 0.749)   // Neon
    private let softViolet = Color(red: 0.710, green: 0.435, blue: 0.980)   // Hydrogen
    private let neutralSlate = Color.white.opacity(0.42)                    // Other

    public init(telemetry: LocalTelemetrySummary) {
        self.telemetry = telemetry
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 7.5) {
            headerRow

            if !telemetry.modelStatsWeekly.isEmpty {
                modelDistributionSection
            }

            if !telemetry.lastSevenDays.isEmpty {
                sevenDaySparkChart
            }

            footerSourceLine
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .fill(cardSurfaceFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .strokeBorder(cardHairline, lineWidth: 0.5)
                )
        )
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 5.5) {
            Text("Local Activity")
                .font(.system(size: 12, weight: .semibold))
                .tracking(-0.1)
                .foregroundStyle(primaryText)
                .fixedSize(horizontal: true, vertical: false)

            Text("7d")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(badgeText)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.2)
                .background(Capsule().fill(badgeBackground))
                .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 4)

            Text("\(telemetry.weeklyTurns.formatted()) turns · \(TokenFormatters.compact(telemetry.weeklyActiveTokens))")
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
        }
    }

    private var modelDistributionSection: some View {
        let stats = telemetry.modelStatsWeekly
        let totalWeight = max(
            1.0,
            stats.reduce(0.0) { $0 + Double(max($1.activeTokens, $1.turns * 1_000)) }
        )

        return VStack(alignment: .leading, spacing: 6) {
            // Apple HIG / Google Cloud multi-segment proportional bar
            GeometryReader { geo in
                let gapCount = CGFloat(max(0, stats.count - 1))
                let availableWidth = max(10, geo.size.width - gapCount * 1.5)

                HStack(spacing: 1.5) {
                    ForEach(stats) { stat in
                        let weight = Double(max(stat.activeTokens, stat.turns * 1_000))
                        let segWidth = max(4, availableWidth * CGFloat(weight / totalWeight))

                        RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                            .fill(color(for: stat.family))
                            .frame(width: segWidth, height: 3.5)
                    }
                }
            }
            .frame(height: 3.5)

            // Crisp 2-column tabular legend without bulky pill containers
            let columns = [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 3.5) {
                ForEach(stats) { stat in
                    HStack(spacing: 4.5) {
                        Circle()
                            .fill(color(for: stat.family))
                            .frame(width: 5, height: 5)

                        Text(stat.family.rawValue)
                            .font(.system(size: 10, weight: .medium))
                            .tracking(-0.08)
                            .foregroundStyle(Color.white.opacity(0.84))
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        Text("\(TokenFormatters.compact(stat.turns)) · \(TokenFormatters.compact(stat.activeTokens))")
                            .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
    }

    private var sevenDaySparkChart: some View {
        let days = telemetry.lastSevenDays
        let maxMetric = max(
            1,
            days.map { max($0.activeTokens, $0.turns * 1_000) }.max() ?? 1
        )
        let maxBarHeight: CGFloat = 15

        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isToday = index == days.count - 1
                let metric = max(day.activeTokens, day.turns * 1_000)
                let barHeight: CGFloat = metric <= 0
                    ? 2.0
                    : max(2.5, maxBarHeight * CGFloat(metric) / CGFloat(maxMetric))

                VStack(spacing: 2.5) {
                    Spacer(minLength: 0)

                    RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                        .fill(
                            isToday
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: [googleBlue, geminiTeal],
                                        startPoint: .bottom,
                                        endPoint: .top
                                    )
                                )
                                : AnyShapeStyle(Color.white.opacity(0.20))
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: barHeight)

                    Text(String(day.shortWeekday.prefix(1)))
                        .font(.system(size: 8.5, weight: isToday ? .semibold : .regular))
                        .foregroundStyle(isToday ? Color.white.opacity(0.82) : Color.white.opacity(0.42))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 26)
        .padding(.top, 1)
    }

    private var footerSourceLine: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Image(systemName: "macwindow")
                    .font(.system(size: 8.5, weight: .medium))
                Text("\(telemetry.desktopWeeklyTurns.formatted())")
                    .font(.system(size: 9.5, weight: .regular).monospacedDigit())
            }
            .foregroundStyle(secondaryText)

            Text("·")
                .font(.system(size: 9.5))
                .foregroundStyle(Color.white.opacity(0.25))

            HStack(spacing: 3) {
                Image(systemName: "terminal")
                    .font(.system(size: 8.5, weight: .medium))
                Text("CLI \(telemetry.cliWeeklyTurns.formatted())")
                    .font(.system(size: 9.5, weight: .regular).monospacedDigit())
            }
            .foregroundStyle(secondaryText)

            Spacer(minLength: 4)

            Text("5h: \(telemetry.sessionTurns.formatted())t · \(TokenFormatters.compact(telemetry.sessionActiveTokens))")
                .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                .foregroundStyle(secondaryText)
                .lineLimit(1)
        }
    }

    private func color(for family: ModelFamily) -> Color {
        switch family {
        case .carbon:
            return googleBlue
        case .neon:
            return geminiTeal
        case .hydrogen:
            return softViolet
        case .other:
            return neutralSlate
        }
    }
}
