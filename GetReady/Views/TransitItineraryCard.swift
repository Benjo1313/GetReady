import SwiftUI

struct TransitItineraryRow: View {
    let itinerary: TransitItinerary
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .center, spacing: GetReadyTheme.Spacing.md) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if let agency = itinerary.agencyLabel {
                            Text(agency)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(GetReadyTheme.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(GetReadyTheme.border.opacity(0.45), in: Capsule())
                        }

                        ForEach(itinerary.transitLegs.prefix(3)) { leg in
                            TransitLegBadge(leg: leg)
                        }
                    }

                    HStack(spacing: 6) {
                        Text("Leave \(itinerary.startTime.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(GetReadyTheme.textPrimary)
                        Image(systemName: "arrow.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GetReadyTheme.textSecondary)
                        Text(itinerary.endTime.formatted(date: .omitted, time: .shortened))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GetReadyTheme.textSecondary)
                        Text("· \(itinerary.durationMinutes) min")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GetReadyTheme.textSecondary)
                            .monospacedDigit()
                    }

                    if let stop = itinerary.boardingStopName, !stop.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: itinerary.primaryTransitLeg?.mode.sfSymbol ?? "bus.fill")
                                .font(.caption2)
                            Text("Board at \(stop)")
                                .lineLimit(1)
                            if let headsign = itinerary.primaryTransitLeg?.headsign, !headsign.isEmpty {
                                Text("→ \(headsign)")
                                    .lineLimit(1)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(GetReadyTheme.textSecondary)
                    }
                }

                Spacer(minLength: 4)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? GetReadyTheme.mintDeep : GetReadyTheme.border)
            }
            .padding(GetReadyTheme.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .fill(isSelected ? GetReadyTheme.mint.opacity(0.14) : GetReadyTheme.background)
            )
            .overlay {
                RoundedRectangle(cornerRadius: GetReadyTheme.Radius.small, style: .continuous)
                    .stroke(
                        isSelected ? GetReadyTheme.mintDeep : GetReadyTheme.border.opacity(0.7),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
        }
        .buttonStyle(.plain)
    }
}

struct TransitLegBadge: View {
    let leg: TransitLeg

    private var badgeColor: Color {
        if let hexColor = GetReadyTheme.color(fromHex: leg.routeColorHex) {
            return hexColor
        }
        switch leg.mode {
        case .bus: return GetReadyTheme.cobalt
        case .subway, .rail: return GetReadyTheme.berry
        case .tram: return GetReadyTheme.mintDeep
        case .ferry: return GetReadyTheme.cobaltDeep
        default: return GetReadyTheme.textSecondary
        }
    }

    private var textColor: Color {
        if let hexColor = GetReadyTheme.color(fromHex: leg.routeTextColorHex) {
            return hexColor
        }
        return .white
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: leg.mode.sfSymbol)
                .font(.caption2.weight(.bold))
            Text(leg.badgeLabel)
                .font(.caption.weight(.bold))
                .lineLimit(1)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(badgeColor, in: Capsule())
    }
}
