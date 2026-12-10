import SwiftUI

struct GetReadyScreenBackground: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                GetReadyTheme.background

                Circle()
                    .fill(GetReadyTheme.backgroundAccent.opacity(0.55))
                    .frame(width: proxy.size.width * 0.9)
                    .offset(
                        x: proxy.size.width * 0.46,
                        y: proxy.size.height * 0.48
                    )

                Circle()
                    .fill(GetReadyTheme.coral.opacity(0.08))
                    .frame(width: proxy.size.width * 0.62)
                    .offset(
                        x: -proxy.size.width * 0.44,
                        y: -proxy.size.height * 0.45
                    )
            }
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct GetReadyCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(
        padding: CGFloat = GetReadyTheme.Spacing.lg,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(GetReadyTheme.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.medium, style: .continuous)
                    .stroke(GetReadyTheme.border.opacity(0.65), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.055), radius: 12, y: 5)
    }
}

struct GetReadyPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .background {
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .fill(isEnabled ? GetReadyTheme.primaryGradient : disabledGradient)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(isEnabled ? 1 : 0.52)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }

    private var disabledGradient: LinearGradient {
        LinearGradient(
            colors: [GetReadyTheme.textSecondary.opacity(0.45)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

struct GetReadyOutlineButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(GetReadyTheme.berry)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .background(GetReadyTheme.surface.opacity(configuration.isPressed ? 0.72 : 1))
            .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .stroke(GetReadyTheme.berry.opacity(isEnabled ? 0.9 : 0.35), lineWidth: 1.5)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct GetReadySectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xs) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(GetReadyTheme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(GetReadyTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GetReadyProgressHeader: View {
    let step: Int
    let total: Int

    var body: some View {
        VStack(spacing: GetReadyTheme.Spacing.sm) {
            HStack(spacing: GetReadyTheme.Spacing.sm) {
                ForEach(1...total, id: \.self) { index in
                    Circle()
                        .fill(index <= step ? activeColor(for: index) : GetReadyTheme.border)
                        .frame(width: 10, height: 10)
                    if index < total {
                        Capsule()
                            .fill(index < step ? GetReadyTheme.orange : GetReadyTheme.border)
                            .frame(maxWidth: 32, minHeight: 2, maxHeight: 2)
                    }
                }
            }
            .accessibilityHidden(true)

            Text("STEP \(step) OF \(total)")
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(GetReadyTheme.berry)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step) of \(total)")
    }

    private func activeColor(for index: Int) -> Color {
        index == step ? GetReadyTheme.berry : GetReadyTheme.orange
    }
}

struct GetReadyStatusPill: View {
    let label: String
    let color: Color
    var systemImage: String?

    var body: some View {
        HStack(spacing: GetReadyTheme.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(label)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(color)
        .padding(.horizontal, GetReadyTheme.Spacing.md)
        .padding(.vertical, 7)
        .background(color.opacity(0.14), in: Capsule())
    }
}

struct GetReadyChoiceChip: View {
    let label: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: GetReadyTheme.Spacing.sm) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .imageScale(.small)
            }
        }
        .foregroundStyle(isSelected ? Color.white : GetReadyTheme.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 46)
        .padding(.horizontal, GetReadyTheme.Spacing.md)
        .background(isSelected ? AnyShapeStyle(GetReadyTheme.primaryGradient) : AnyShapeStyle(GetReadyTheme.surface))
        .clipShape(RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous))
        .overlay {
            if !isSelected {
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .stroke(GetReadyTheme.border, lineWidth: 1)
            }
        }
    }
}

struct GetReadyIconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct GetReadySegmentedProgress: View {
    let fraction: Double
    var segmentCount = 12

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<segmentCount, id: \.self) { index in
                Capsule()
                    .fill(color(for: index))
                    .frame(maxWidth: .infinity, minHeight: 6, maxHeight: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }

    private func color(for index: Int) -> Color {
        let threshold = Int((fraction * Double(segmentCount)).rounded(.up))
        guard index < threshold else { return GetReadyTheme.border }

        let midpoint = segmentCount / 2
        return index < midpoint ? GetReadyTheme.coral : GetReadyTheme.mint
    }
}

extension View {
    func getReadyScreenBackground() -> some View {
        background(GetReadyScreenBackground())
            .foregroundStyle(GetReadyTheme.textPrimary)
            .tint(GetReadyTheme.berry)
    }
}
