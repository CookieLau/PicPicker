import PicPickerCore
import SwiftUI

/// Compact Lightroom-style RGB + Luminance histogram canvas with clickable shadow/highlight clipping badges.
public struct HistogramView: View {
    public let histogram: HistogramData?
    public let showClippingWarning: Bool
    public let onToggleClipping: () -> Void
    public let l10n: LocalizationManager

    @Environment(\.colorScheme) private var colorScheme

    public init(
        histogram: HistogramData?,
        showClippingWarning: Bool,
        onToggleClipping: @escaping () -> Void,
        l10n: LocalizationManager
    ) {
        self.histogram = histogram
        self.showClippingWarning = showClippingWarning
        self.onToggleClipping = onToggleClipping
        self.l10n = l10n
    }

    private var canvasBackground: Color {
        colorScheme == .dark ? Color(white: 0.10) : Color(white: 0.94)
    }

    private var gridLineColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            canvasBackground

            Canvas { context, size in
                drawExposureGrid(in: &context, size: size)

                guard let histogram else { return }
                drawHistogramCurves(histogram, in: &context, size: size)
            }

            if histogram == nil {
                VStack {
                    Spacer()
                    Text("—")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            // Lightroom-style top corner clipping indicator badges
            HStack(alignment: .top, spacing: 6) {
                clippingBadge(
                    prefix: "S",
                    percent: histogram?.shadowClippedPercent ?? 0,
                    isClipped: histogram?.hasShadowClipping ?? false,
                    activeColor: Color(hex: "#0A84FF"),
                    helpText: localized(
                        "histogram.shadow_clipping",
                        en: "Shadow Clipping — Click or press J to toggle overlay",
                        zh: "暗部溢出 — 点击或按 J 切换溢出警告"
                    )
                )

                Spacer(minLength: 4)

                clippingBadge(
                    prefix: "H",
                    percent: histogram?.highlightClippedPercent ?? 0,
                    isClipped: histogram?.hasHighlightClipping ?? false,
                    activeColor: Color(hex: "#FF453A"),
                    helpText: localized(
                        "histogram.highlight_clipping",
                        en: "Highlight Clipping — Click or press J to toggle overlay",
                        zh: "高光溢出 — 点击或按 J 切换溢出警告"
                    )
                )
            }
            .padding(.horizontal, 6)
            .padding(.top, 5)
        }
        .frame(height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    showClippingWarning
                        ? Color(hex: "#FF9F0A").opacity(0.75)
                        : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10),
                    lineWidth: showClippingWarning ? 1.25 : 0.75
                )
        )
    }

    // MARK: - Canvas Drawing

    private func drawExposureGrid(in context: inout GraphicsContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }

        var gridPath = Path()
        for quarter in 1...3 {
            let x = size.width * CGFloat(quarter) / 4.0
            gridPath.move(to: CGPoint(x: x, y: 0))
            gridPath.addLine(to: CGPoint(x: x, y: size.height))
        }

        let midY = size.height * 0.5
        gridPath.move(to: CGPoint(x: 0, y: midY))
        gridPath.addLine(to: CGPoint(x: size.width, y: midY))

        context.stroke(
            gridPath,
            with: .color(gridLineColor),
            style: StrokeStyle(lineWidth: 0.75)
        )
    }

    private func drawHistogramCurves(
        _ data: HistogramData,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        guard size.width > 0, size.height > 0 else { return }

        // Reserve subtle headroom at the top so corner clipping badges remain legible
        let topInset: CGFloat = 18
        let drawableHeight = max(1, size.height - topInset)

        let redColor = colorScheme == .dark
            ? Color(red: 1.0, green: 0.27, blue: 0.23).opacity(0.45)
            : Color(red: 0.90, green: 0.22, blue: 0.20).opacity(0.34)
        let greenColor = colorScheme == .dark
            ? Color(red: 0.19, green: 0.82, blue: 0.35).opacity(0.45)
            : Color(red: 0.15, green: 0.68, blue: 0.30).opacity(0.34)
        let blueColor = colorScheme == .dark
            ? Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.48)
            : Color(red: 0.05, green: 0.45, blue: 0.92).opacity(0.36)

        context.drawLayer { layer in
            if colorScheme == .dark {
                layer.blendMode = .plusLighter
            }

            if let redArea = areaPath(for: data.red, size: size, drawableHeight: drawableHeight) {
                layer.fill(redArea, with: .color(redColor))
            }
            if let greenArea = areaPath(for: data.green, size: size, drawableHeight: drawableHeight) {
                layer.fill(greenArea, with: .color(greenColor))
            }
            if let blueArea = areaPath(for: data.blue, size: size, drawableHeight: drawableHeight) {
                layer.fill(blueArea, with: .color(blueColor))
            }
        }

        // Crisp luminance overlay on top
        let lumaFill = colorScheme == .dark
            ? Color.white.opacity(0.20)
            : Color.black.opacity(0.12)
        let lumaStroke = colorScheme == .dark
            ? Color.white.opacity(0.78)
            : Color.black.opacity(0.58)

        if let lumaArea = areaPath(for: data.luminance, size: size, drawableHeight: drawableHeight) {
            context.fill(lumaArea, with: .color(lumaFill))
        }
        if let lumaLine = linePath(for: data.luminance, size: size, drawableHeight: drawableHeight) {
            context.stroke(
                lumaLine,
                with: .color(lumaStroke),
                style: StrokeStyle(lineWidth: 1.0, lineJoin: .round)
            )
        }
    }

    private func areaPath(for bins: [Float], size: CGSize, drawableHeight: CGFloat) -> Path? {
        guard bins.count >= 2 else { return nil }

        let stepX = size.width / CGFloat(bins.count - 1)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))

        for (index, rawValue) in bins.enumerated() {
            let clamped = CGFloat(min(max(rawValue, 0), 1))
            let x = CGFloat(index) * stepX
            let y = size.height - clamped * drawableHeight
            path.addLine(to: CGPoint(x: x, y: y))
        }

        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    private func linePath(for bins: [Float], size: CGSize, drawableHeight: CGFloat) -> Path? {
        guard bins.count >= 2 else { return nil }

        let stepX = size.width / CGFloat(bins.count - 1)
        var path = Path()

        for (index, rawValue) in bins.enumerated() {
            let clamped = CGFloat(min(max(rawValue, 0), 1))
            let x = CGFloat(index) * stepX
            let y = size.height - clamped * drawableHeight
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }

        return path
    }

    // MARK: - Clipping Indicator Badges

    private func clippingBadge(
        prefix: String,
        percent: Double,
        isClipped: Bool,
        activeColor: Color,
        helpText: String
    ) -> some View {
        let clampedPercent = max(0, min(100, percent))
        let formatted = String(format: "%@: %.1f%%", prefix, clampedPercent)

        return Button(action: onToggleClipping) {
            HStack(spacing: 3.5) {
                ClippingTriangle()
                    .fill(isClipped ? activeColor : Color.secondary.opacity(0.45))
                    .frame(width: 7, height: 6)

                Text(formatted)
                    .font(.system(size: 9.5, weight: isClipped ? .semibold : .medium, design: .monospaced))
                    .foregroundStyle(
                        isClipped
                            ? activeColor
                            : Color.secondary.opacity(0.85)
                    )
            }
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(
                        isClipped
                            ? activeColor.opacity(colorScheme == .dark ? 0.18 : 0.12)
                            : Color(nsColor: .controlBackgroundColor).opacity(colorScheme == .dark ? 0.72 : 0.82)
                    )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isClipped
                            ? activeColor.opacity(showClippingWarning ? 0.85 : 0.45)
                            : Color.primary.opacity(0.10),
                        lineWidth: showClippingWarning && isClipped ? 1.0 : 0.6
                    )
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private func localized(_ key: String, en: String, zh: String) -> String {
        let translated = l10n.t(key)
        if translated != key {
            return translated
        }
        return l10n.effectiveLanguageCode == "zh-Hans" ? zh : en
    }
}

/// Classic Lightroom-style upward-pointing clipping indicator triangle.
private struct ClippingTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
