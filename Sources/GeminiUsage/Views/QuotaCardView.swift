import SwiftUI

public struct QuotaCardView: View {
    public let title: String
    public let bucket: QuotaBucket
    public let percentageMode: PercentageDisplayMode
    public let now: Date

    private let cardSurfaceFill = Color.white.opacity(0.055)
    private let cardHairline = Color.white.opacity(0.095)
    private let primaryText = Color.white.opacity(0.94)
    private let secondaryText = Color.white.opacity(0.52)
    private let badgeText = Color.white.opacity(0.70)
    private let badgeBackground = Color.white.opacity(0.085)
    private let trackBackground = Color.white.opacity(0.11)
    private let tickHalo = Color(red: 0.12, green: 0.12, blue: 0.135)

    public init(
        title: String,
        bucket: QuotaBucket,
        percentageMode: PercentageDisplayMode,
        now: Date = Date()
    ) {
        self.title = title
        self.bucket = bucket
        self.percentageMode = percentageMode
        self.now = now
    }

    private var displayedPercent: Int {
        switch percentageMode {
        case .used:
            return bucket.usedPercentInt
        case .remaining:
            return bucket.remainingPercentInt
        }
    }

    private var fraction: Double {
        switch percentageMode {
        case .used:
            return bucket.usedFraction
        case .remaining:
            return bucket.clampedRemainingFraction
        }
    }

    private var severityColor: Color {
        switch bucket.severity(relativeTo: now) {
        case .healthy:
            return Color(red: 0.188, green: 0.820, blue: 0.345) // Apple System Green #30D158
        case .warning:
            return Color(red: 1.000, green: 0.624, blue: 0.039) // Apple System Amber #FF9F0A
        case .critical:
            return Color(red: 1.000, green: 0.271, blue: 0.227) // Apple System Red #FF453A
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6.5) {
            topRow
            progressBarRow
            bottomRow
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .fill(cardSurfaceFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .strokeBorder(cardHairline, lineWidth: 0.5)
                )
        )
    }

    private var topRow: some View {
        HStack(alignment: .center, spacing: 5.5) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .tracking(-0.1)
                .foregroundStyle(primaryText)
                .lineLimit(1)

            Text(bucket.windowBadgeTitle)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(badgeText)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(
                    Capsule()
                        .fill(badgeBackground)
                )

            Spacer(minLength: 6)

            HStack(alignment: .firstTextBaseline, spacing: 2.5) {
                Text("\(displayedPercent)%")
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(severityColor)

                Text(percentageMode.suffixLabel)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(severityColor.opacity(0.92))
            }
        }
    }

    private var progressBarRow: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let filledWidth: CGFloat = fraction <= 0.004
                ? 0
                : min(width, max(4.0, width * CGFloat(fraction)))

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(trackBackground)
                    .frame(width: width, height: 4.0)
                    .offset(y: 2.5)

                if filledWidth > 0 {
                    Capsule()
                        .fill(severityColor)
                        .frame(width: filledWidth, height: 4.0)
                        .offset(y: 2.5)
                        .animation(.easeInOut(duration: 0.22), value: fraction)
                }

                if width > 4,
                   let elapsed = bucket.elapsedWindowFraction(relativeTo: now),
                   bucket.usedFraction > 0.005 {
                    let tickFraction = percentageMode == .used ? elapsed : (1.0 - elapsed)
                    let tickX = min(max(1.5, width * CGFloat(tickFraction)), width - 1.5)

                    RoundedRectangle(cornerRadius: 1.0, style: .continuous)
                        .fill(severityColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1.0, style: .continuous)
                                .stroke(tickHalo, lineWidth: 0.6)
                        )
                        .frame(width: 2.0, height: 9.0)
                        .position(x: tickX, y: 4.5)
                }
            }
        }
        .frame(height: 9)
    }

    private var bottomRow: some View {
        Text(bucket.formattedResetText(relativeTo: now))
            .font(.system(size: 10.5, weight: .regular))
            .tracking(-0.05)
            .foregroundStyle(secondaryText)
            .lineLimit(1)
    }
}
