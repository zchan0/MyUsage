import SwiftUI

struct ProviderUsageInstrument: View {
    private enum Scope: String, CaseIterable {
        case today = "Today"
        case thirtyDays = "30d"
    }

    let report: LocalUsageReport
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var scopeNamespace
    @State private var scope: Scope = .thirtyDays
    @State private var hoveredIndex: Int?
    @State private var hoveredScope: Scope?

    private var palette: PopoverPalette { PopoverPalette(colorScheme) }

    var body: some View {
        let summary = scope == .today ? report.summaryToday : report.summary30d
        let slots = scope == .today ? report.hours : report.days
        let hoveredSlot = hoveredIndex.flatMap { slots.indices.contains($0) ? slots[$0] : nil }
        let tokens = hoveredSlot?.totalTokens ?? summary.totalTokens
        let cost = hoveredSlot?.costUSD ?? summary.costUSD

        GlassSheet {
            VStack(alignment: .leading, spacing: 0) {
                header(summary: summary, hoveredSlot: hoveredSlot, tokens: tokens, cost: cost)
                sparkbars(slots)
                    .padding(.top, 11)
                axis(slots)
                    .padding(.top, 4)

                if !report.orderedModelNames.isEmpty {
                    PopoverHairline()
                        .padding(.top, 11)
                    let rows = hoveredSlot.map { report.modelRows(for: $0) } ?? report.modelRows(for: summary)
                    let costMinWidth = costColumnMinWidth
                    VStack(spacing: 6.5) {
                        ForEach(rows) { row in
                            modelRow(row, totalTokens: tokens, totalCost: cost,
                                     costColumnMinWidth: costMinWidth)
                        }
                    }
                    .padding(.top, 9)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 14)
        }
    }

    private func header(
        summary: LocalUsageReport.ScopeSummary,
        hoveredSlot: LocalUsageReport.Bucket?,
        tokens: Int,
        cost: Double
    ) -> some View {
        let hasUnpriced = hoveredSlot?.hasUnpricedTokens ?? summary.hasUnpricedTokens
        let hit = hoveredSlot.map(\.cacheHitRate) ?? summary.cacheHitRate
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(TokenCountFormatter.string(tokens))
                        .font(.system(size: 19, weight: .semibold))
                        .tracking(-0.475)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkPrimary)
                        .contentTransition(.numericText())
                        .animation(PopoverMotion.numeric, value: tokens)
                    Text("tokens")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                scopePill
            }
            subtitle(label: hoveredSlot?.label, tokens: tokens, hit: hit, cost: cost,
                     hasUnpriced: hasUnpriced)
        }
    }

    private func subtitle(
        label: String?, tokens: Int, hit: Double?, cost: Double, hasUnpriced: Bool
    ) -> some View {
        let cache = hit.flatMap { rate in rate > 0 ? String(format: "%.1f%% cache", rate) : nil }
        let pricingUnavailable = report.hasCost && tokens > 0 && cost <= 0 && hasUnpriced
        let showsCost = cost > 0 || pricingUnavailable
        let detail: String?
        let tooltip: String
        if cost > 0 {
            detail = formattedCost(cost, hasUnpriced: hasUnpriced)
            tooltip = costHelp(hasUnpriced: hasUnpriced)
        } else if pricingUnavailable {
            detail = "—"
            tooltip = "Pricing unavailable for this model"
        } else {
            detail = tokens == 0 ? "No activity recorded" : nil
            tooltip = ""
        }

        return HStack(spacing: 4) {
            if let label {
                Text(label)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                if cache != nil || detail != nil { separator }
            }

            if let cache {
                Text(cache)
                    .help("Prompt cache hit rate")
                if detail != nil { separator }
            }

            if let detail {
                Text(detail)
                    .fontWeight(showsCost ? .medium : .regular)
                    .foregroundStyle(showsCost ? palette.inkPrimary : palette.inkSecondary)
                    .help(tooltip)
            }
        }
        .font(.system(size: 10.5))
        .monospacedDigit()
        .foregroundStyle(palette.inkSecondary)
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 13, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var separator: some View {
        Text("·").foregroundStyle(palette.inkQuaternary).accessibilityHidden(true)
    }

    private var scopePill: some View {
        GlassEffectContainer(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(Scope.allCases, id: \.self) { option in
                    let selected = option == scope
                    Button {
                        withAnimation(PopoverMotion.selection) {
                            scope = option
                            hoveredIndex = nil
                        }
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 10, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected || hoveredScope == option ? palette.inkPrimary : palette.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                            .background {
                                if selected {
                                    PopoverLens(shape: Capsule())
                                        .matchedGeometryEffect(id: "scopeLens", in: scopeNamespace)
                                        .transition(.identity)
                                }
                            }
                            .glassEffect(selected ? .clear.interactive() : .identity, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hoveredScope = option }
                        else if hoveredScope == option { hoveredScope = nil }
                    }
                    .animation(PopoverMotion.hover, value: hoveredScope)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(2)
        .frame(width: 92)
        .background { PopoverWell(shape: Capsule()) }
    }

    private func sparkbars(_ slots: [LocalUsageReport.Bucket]) -> some View {
        let useCost = report.hasCost
        let values = useCost ? slots.map(\.costUSD) : slots.map { Double($0.totalTokens) }
        let maximum = values.max() ?? 0
        let peak = useCost ? maximum : max(1, maximum)
        let currentIndex: Int? = switch scope {
        case .thirtyDays:
            values.indices.last
        case .today:
            Calendar.current.component(.hour, from: .now)
        }
        let gap: CGFloat = 3

        return GeometryReader { geometry in
            let slotCount = values.count
            let width = max(0, (geometry.size.width - gap * CGFloat(max(0, slotCount - 1))) / CGFloat(max(1, slotCount)))
            let stride = width + gap
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(values.indices, id: \.self) { index in
                    let value = values[index]
                    let focused = hoveredIndex == index
                    let dimmed = hoveredIndex != nil && !focused
                    let hasActivity = value > 0
                    let isCurrent = index == currentIndex && hasActivity
                    let proportion = peak > 0 ? value / peak : 0
                    let height = hasActivity && peak > 0
                        ? max(0.11, useCost ? proportion : sqrt(proportion))
                        : 0.04
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(barColor(hasActivity: hasActivity, focused: focused, isCurrent: isCurrent))
                        .opacity(dimmed ? 0.34 : (isCurrent && !focused ? 0.88 : 1))
                        .scaleEffect(x: focused ? 1.12 : 1, y: focused ? 1.03 : 1, anchor: .bottom)
                        .animation(PopoverMotion.hover, value: hoveredIndex)
                        .frame(width: width, height: max(2, geometry.size.height * height))
                        .animation(PopoverMotion.meter, value: height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .overlay {
                if let hoveredIndex, values.indices.contains(hoveredIndex) {
                    Rectangle()
                        .fill(palette.inkTertiary.opacity(0.35))
                        .frame(width: 1, height: geometry.size.height)
                        .position(x: CGFloat(hoveredIndex) * stride + width / 2, y: geometry.size.height / 2)
                        .animation(PopoverMotion.hover, value: hoveredIndex)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(PopoverMotion.hover, value: hoveredIndex == nil)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    guard slotCount > 0, stride > 0 else { return }
                    let rawIndex = Int((max(0, location.x) + gap / 2) / stride)
                    hoveredIndex = max(0, min(rawIndex, slotCount - 1))
                case .ended:
                    hoveredIndex = nil
                }
            }
        }
        .frame(height: 50)
        .accessibilityHidden(true)
    }

    private func barColor(hasActivity: Bool, focused: Bool, isCurrent: Bool) -> Color {
        if focused { return palette.sparkFocus }
        if !hasActivity { return palette.sparkEmpty }
        return isCurrent ? palette.sparkToday : palette.sparkIdle
    }

    private func axis(_ slots: [LocalUsageReport.Bucket]) -> some View {
        let caption = if report.hasCost {
            scope == .today ? "Today cost" : "30-day cost"
        } else {
            scope == .today ? "Today hourly" : "30-day trend"
        }
        return HStack {
            Text(slots.first?.label ?? "")
            Spacer()
            Text(slots.last?.label ?? "")
        }
        .overlay {
            Text(caption)
        }
        .font(.system(size: 9.5))
        .monospacedDigit()
        .foregroundStyle(palette.inkTertiary)
    }

    private var costColumnMinWidth: CGFloat {
        let maxChars = report.modelRows(for: report.summary30d)
            .map { $0.costUSD > 0 ? formattedCost($0.costUSD, hasUnpriced: $0.hasUnpricedTokens).count : 0 }
            .max() ?? 0
        return max(50, ceil(CGFloat(maxChars) * 7.5))
    }

    private func modelRow(
        _ row: LocalUsageReport.ModelSummary,
        totalTokens: Int,
        totalCost: Double,
        costColumnMinWidth: CGFloat
    ) -> some View {
        let share: Double = if report.hasCost && totalCost > 0 {
            row.costUSD > 0 ? max(0.08, row.costUSD / totalCost) : (row.tokens > 0 ? 0.08 : 0)
        } else {
            row.tokens > 0 ? max(0.08, Double(row.tokens) / Double(max(1, totalTokens))) : 0
        }
        let dimmed = row.tokens == 0 && row.costUSD <= 0
        return HStack(spacing: 8) {
            Capsule()
                .fill(palette.track)
                .frame(width: 28, height: 3.5)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(palette.inkSecondary.opacity(0.62))
                        .frame(width: 28 * min(1, share))
                        .animation(PopoverMotion.meter, value: share)
                }
                .accessibilityHidden(true)

            Text(row.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .help(row.name)

            Spacer(minLength: 0)

            Text(TokenCountFormatter.string(row.tokens))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .contentTransition(.numericText())
                .animation(PopoverMotion.numeric, value: row.tokens)
                .frame(minWidth: 44, alignment: .trailing)
                .accessibilityLabel("\(row.tokens) tokens")

            if report.hasCost {
                let display = row.costUSD > 0
                    ? formattedCost(row.costUSD, hasUnpriced: row.hasUnpricedTokens)
                    : "—"
                Text(display)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .contentTransition(.numericText())
                    .animation(PopoverMotion.numeric, value: row.costUSD)
                    .frame(minWidth: costColumnMinWidth, alignment: .trailing)
                    .help(row.costUSD > 0
                          ? costHelp(hasUnpriced: row.hasUnpricedTokens)
                          : (row.hasUnpricedTokens ? "Pricing unavailable for this model" : ""))
            }
        }
        .monospacedDigit()
        .opacity(dimmed ? 0.36 : 1)
        .animation(PopoverMotion.hover, value: dimmed)
        .accessibilityElement(children: .combine)
    }

    private func formattedCost(_ cost: Double, hasUnpriced: Bool) -> String {
        let base = costText(cost)
        switch report.costBasis {
        case .none, .reported:
            return base
        case .estimated:
            if cost < 0.005 { return hasUnpriced ? "≥\(base)" : base }
            return hasUnpriced ? "≥\(base)" : "~\(base)"
        }
    }

    private func costText(_ cost: Double) -> String {
        if cost > 0 && cost < 0.005 { return "<$0.01" }
        return String(format: "$%.2f", cost)
    }

    private func costHelp(hasUnpriced: Bool) -> String {
        switch report.costBasis {
        case .none:
            return ""
        case .reported:
            return "Cost reported directly by local session logs."
        case .estimated:
            if report.hasReportedCost {
                return hasUnpriced
                    ? "Includes logged costs and API-equivalent estimates. Some models lack pricing."
                    : "Includes logged costs and API-equivalent estimates from local tokens."
            }
            return hasUnpriced
                ? "Partial API-equivalent estimate from local tokens (some models lack pricing; not billed on subscriptions)."
                : "API-equivalent estimate from local tokens and reference model pricing (not billed on subscriptions)."
        }
    }
}

#if DEBUG
#Preview("Local usage · Claude · Light") {
    ProviderUsageInstrument(report: PreviewFixtures.localUsage(for: .claude))
        .padding(11)
        .frame(width: PopoverLayout.width)
        .background { PopoverGlassSurface() }
        .preferredColorScheme(.light)
}

#Preview("Local usage · Claude · Dark") {
    ProviderUsageInstrument(report: PreviewFixtures.localUsage(for: .claude))
        .padding(11)
        .frame(width: PopoverLayout.width)
        .background { PopoverGlassSurface() }
        .preferredColorScheme(.dark)
}

#Preview("Local usage · Codex") {
    ProviderUsageInstrument(report: PreviewFixtures.localUsage(for: .codex))
        .padding(11)
        .frame(width: PopoverLayout.width)
        .background { PopoverGlassSurface() }
}
#endif
