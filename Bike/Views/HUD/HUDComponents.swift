#if os(macOS)
import AppKit
#endif
import SwiftUI

// MARK: - Background

struct HUDBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background
            RadialGradient(colors: [theme.backgroundGlow, .clear], center: .top, startRadius: 0, endRadius: 900)
            if theme.showGrid {
                Canvas { ctx, size in
                    var path = Path()
                    let step: CGFloat = 36
                    stride(from: 0, through: size.width, by: step).forEach {
                        path.move(to: CGPoint(x: $0, y: 0))
                        path.addLine(to: CGPoint(x: $0, y: size.height))
                    }
                    stride(from: 0, through: size.height, by: step).forEach {
                        path.move(to: CGPoint(x: 0, y: $0))
                        path.addLine(to: CGPoint(x: size.width, y: $0))
                    }
                    ctx.stroke(path, with: .color(theme.accent.opacity(0.05)), lineWidth: 1)
                }
            }
            if theme.showHairlines {
                Canvas { ctx, size in
                    // Fixed pseudo-random columns so the pattern doesn't shift between frames.
                    var path = Path()
                    var seed: UInt64 = 0x9E3779B97F4A7C15
                    for _ in 0..<14 {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        let x = CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1) * size.width
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    ctx.stroke(path, with: .color(theme.primary.opacity(0.06)), lineWidth: 0.5)
                }
            }
            if theme.showScanlines {
                Canvas { ctx, size in
                    var path = Path()
                    stride(from: 0, through: size.height, by: 3).forEach {
                        path.addRect(CGRect(x: 0, y: $0, width: size.width, height: 1))
                    }
                    ctx.fill(path, with: .color(.black.opacity(0.25)))
                }
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Panels

struct CornerBrackets: Shape {
    var length: CGFloat = 14

    func path(in r: CGRect) -> Path {
        var p = Path()
        let l = min(length, r.width / 3, r.height / 3)
        p.move(to: CGPoint(x: r.minX, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - l, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + l))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - l)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - l, y: r.maxY))
        p.move(to: CGPoint(x: r.minX + l, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - l))
        return p
    }
}

struct PanelBackground: View {
    @Environment(\.theme) private var theme
    var highlight: Color?

    var body: some View {
        let edge = highlight ?? theme.accent
        switch theme.panelStyle {
        case .brackets:
            ZStack {
                Rectangle().fill(theme.panel)
                Rectangle().stroke(theme.stroke.opacity(0.5), lineWidth: 1)
                CornerBrackets().stroke(edge, lineWidth: 2).glow(edge, theme, scale: 0.6)
            }
        case .rounded:
            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                .fill(theme.panel)
                .overlay {
                    if let highlight {
                        RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous).stroke(highlight, lineWidth: 2)
                    }
                }
        case .outline:
            RoundedRectangle(cornerRadius: theme.cornerRadius)
                .fill(theme.panel)
                .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).stroke(highlight ?? theme.stroke, lineWidth: 1))
        case .plain:
            Color.clear
        case .rule:
            VStack(spacing: 0) {
                Rectangle().fill(highlight ?? theme.stroke).frame(height: highlight == nil ? 1 : 2)
                Spacer(minLength: 0)
            }
        case .hairline:
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(highlight ?? theme.stroke).frame(height: highlight == nil ? 0.5 : 1)
                    Circle().stroke(highlight ?? theme.accent, lineWidth: 1).frame(width: 6, height: 6).offset(x: -3, y: -3)
                    Rectangle().fill(theme.stroke.opacity(0.5)).frame(width: 0.5, height: min(18, geo.size.height))
                }
            }
        }
    }
}

extension View {
    /// `tint` washes the panel with a colour, drawn between the panel and its content.
    func hudPanel(highlight: Color? = nil, padding: CGFloat = 14, tint: Color? = nil) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    PanelBackground(highlight: highlight)
                    if let tint { PanelTint(color: tint) }
                }
            }
    }
}

private struct PanelTint: View {
    @Environment(\.theme) private var theme
    let color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: max(theme.cornerRadius, 4), style: .continuous).fill(color)
    }
}

struct HUDLabel: View {
    @Environment(\.theme) private var theme
    let text: String
    var size: CGFloat = 12
    var color: Color?

    var body: some View {
        Text(theme.label(text))
            .font(theme.labelFont(size))
            .tracking(theme.labelTracking)
            .foregroundStyle(color ?? theme.label)
            .lineLimit(1)
    }
}

// MARK: - Metric

struct MetricView: View {
    @Environment(\.theme) private var theme
    let label: String
    let value: String
    var unit: String?
    var size: CGFloat = 44
    var color: Color?
    var footnote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HUDLabel(text: label, size: max(11, size * 0.24))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(theme.numberFont(size))
                    .foregroundStyle(color ?? theme.primary)
                    .glow(color ?? theme.primary, theme, scale: 0.5)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if let unit {
                    Text(unit).font(theme.labelFont(max(11, size * 0.3))).foregroundStyle(theme.dim)
                }
            }
            // Always reserve the footnote line so tiles in a row line up.
            Text(footnote ?? " ").font(theme.labelFont(max(10, size * 0.22))).foregroundStyle(theme.dim).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .hudPanel()
    }
}

// MARK: - Target gauge

/// Horizontal bar showing current power against the target band.
struct TargetGauge: View {
    @Environment(\.theme) private var theme
    let power: Int
    let target: ClosedRange<Int>?
    let ftp: Int
    let zone: ZoneStatus
    var ink: Color?        // draw everything in one colour (used on a zone-filled panel)
    var surface: Color?    // colour behind the gauge, used to cut the knob out of the track

    private let track: CGFloat = 10
    private let knob: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let (lo, hi) = scale
            // Keep the knob fully inside the panel at both ends.
            let w = geo.size.width - knob
            let x: (Double) -> CGFloat = { knob / 2 + CGFloat(($0 - lo) / (hi - lo)).clamped() * w }
            let knobColor = ink ?? theme.color(for: zone)
            let base = ink ?? theme.stroke

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(base.opacity(ink == nil ? 0.5 : 0.22))
                    .frame(height: track)

                if let target {
                    // Target range: a solid, softly coloured segment of the track.
                    let x0 = x(Double(target.lowerBound)), x1 = x(Double(target.upperBound))
                    Capsule()
                        .fill((ink ?? theme.bandColor).opacity(ink == nil ? 0.55 : 0.45))
                        .frame(width: max(track, x1 - x0), height: track)
                        .offset(x: x0)
                } else {
                    // Free ride: fill up to current power, small tick at FTP.
                    Capsule()
                        .fill(theme.accent.opacity(0.85))
                        .frame(width: max(track, x(Double(power))), height: track)
                    Capsule()
                        .fill(theme.dim)
                        .frame(width: 2, height: track + 8)
                        .offset(x: x(Double(ftp)) - 1)
                }

                Circle()
                    .fill(knobColor)
                    .overlay(Circle().stroke(surface ?? theme.panel, lineWidth: 4))
                    .frame(width: knob, height: knob)
                    .glow(knobColor, theme, scale: 0.6)
                    .offset(x: x(Double(power)) - knob / 2)
                    .animation(.linear(duration: 0.1), value: power)   // just enough to glide between packets
            }
            .frame(height: geo.size.height)
        }
        .frame(height: knob + 6)
    }

    private var scale: (Double, Double) {
        if let target {
            let span = Double(max(target.upperBound - target.lowerBound, 20))
            return (max(0, Double(target.lowerBound) - span * 1.5), Double(target.upperBound) + span * 1.5)
        }
        return (0, Double(ftp) * 1.5)
    }
}

// MARK: - Progress bar

struct GoalProgressBar: View {
    @Environment(\.theme) private var theme
    let progress: Double
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                HUDLabel(text: title)
                Spacer()
                HUDLabel(text: detail, color: theme.dim)
                Text("\(Int(progress * 100))%")
                    .font(theme.numberFont(16))
                    .foregroundStyle(theme.accent)
            }
            GeometryReader { geo in
                if theme.progressHairline {
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.stroke).frame(height: 0.5)
                        Rectangle().fill(theme.accent).frame(width: geo.size.width * progress, height: 1.5)
                        Circle().fill(theme.background).overlay(Circle().stroke(theme.accent, lineWidth: 1))
                            .frame(width: 9, height: 9)
                            .offset(x: geo.size.width * progress - 4.5)
                    }
                    .frame(maxHeight: .infinity)
                } else if theme.progressSegments > 0 {
                    let n = theme.progressSegments
                    let lit = Int((progress * Double(n)).rounded(.down))
                    HStack(spacing: 3) {
                        ForEach(0..<n, id: \.self) { i in
                            Rectangle()
                                .fill(i < lit ? theme.accent : theme.stroke.opacity(0.35))
                                .glow(i < lit ? theme.accent : .clear, theme, scale: 0.4)
                        }
                    }
                } else {
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.stroke)
                        Capsule().fill(theme.accent).frame(width: geo.size.width * progress)
                    }
                }
            }
            .frame(height: 12)
            .animation(.easeOut(duration: 0.8), value: progress)
        }
    }
}

// MARK: - Charts

/// Workout steps as blocks; height = intensity, with a playhead.
struct WorkoutProfile: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let workout: Workout
    var time: Int?
    var currentIndex: Int?
    var zoneColors = false   // colour each step by its power zone (subtle pastels)
    /// With an FTP, hovering a bar highlights it and shows that step's watts.
    var ftp: Int?
    var scale = 1.0
    @State private var hovered: Int?

    /// Step under a horizontal position, using the same proportional widths as the bars.
    private func step(at x: CGFloat, width: CGFloat) -> Int? {
        let total = Double(max(1, workout.duration))
        var edge: CGFloat = 0
        for (i, step) in workout.steps.enumerated() {
            edge += width * CGFloat(Double(step.duration) / total)
            if x < edge { return i }
        }
        return nil
    }

    var body: some View {
        // Hover is tracked on the bars themselves (not a gesture), so taps still reach a parent button.
        GeometryReader { geo in
            bars
                .onContinuousHover { phase in
                    guard ftp != nil else { return }
                    switch phase {
                    case .active(let p): hovered = step(at: p.x, width: geo.size.width)
                    case .ended: hovered = nil
                    }
                }
                .overlay {
                    if let i = hovered, let ftp, workout.steps.indices.contains(i) {
                        tooltip(i, ftp: ftp, size: geo.size)
                    }
                }
        }
    }

    private func tooltip(_ i: Int, ftp: Int, size: CGSize) -> some View {
        let step = workout.steps[i]
        let total = Double(max(1, workout.duration))
        let start = size.width * CGFloat(Double(workout.startOfStep(i)) / total)
        let mid = start + size.width * CGFloat(Double(step.duration) / total) / 2
        let peak = max(1.2, workout.steps.map(\.high).max() ?? 1)
        let top = size.height * CGFloat(1 - step.mid / peak)
        let watts = step.watts(ftp: ftp, scale: scale)
        let range = watts.lowerBound == watts.upperBound ? "\(watts.lowerBound) W" : "\(watts.lowerBound)–\(watts.upperBound) W"
        return VStack(alignment: .leading, spacing: 1) {
            Text(range).font(.system(size: 12, weight: .semibold).monospacedDigit())
            Text("\(step.name) · \(Fmt.clock(step.duration))").font(.system(size: 10))
                .foregroundStyle(theme.background.opacity(0.75))
        }
        .foregroundStyle(theme.background)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.primary))
        .fixedSize()
        // Centred above the bar, kept inside the chart's width.
        .position(x: min(max(mid, 60), size.width - 60), y: top - 24)
        .allowsHitTesting(false)
    }

    private var bars: some View {
        Canvas { ctx, size in
            let total = Double(max(1, workout.duration))
            let peak = max(1.2, workout.steps.map(\.high).max() ?? 1)
            var x: CGFloat = 0
            for (i, step) in workout.steps.enumerated() {
                let w = size.width * CGFloat(Double(step.duration) / total)
                let h = size.height * CGFloat(step.mid / peak)
                let rect = CGRect(x: x, y: size.height - h, width: max(1, w - 1), height: h)
                let done = time.map { Double($0) >= Double(workout.startOfStep(i) + step.duration) } ?? false
                let current = i == currentIndex
                if i == hovered {
                    ctx.fill(Path(rect), with: .color(theme.primary.opacity(0.12)))
                }
                if zoneColors {
                    let tint = ZonePalette.color(intensity: step.mid, dark: colorScheme == .dark)
                    let opacity = current || i == hovered ? 1 : done ? 0.75 : 0.85
                    // Bars fade towards the baseline, echoing the power chart.
                    ctx.fill(Path(rect), with: .linearGradient(
                        Gradient(colors: [tint.opacity(opacity), tint.opacity(opacity * 0.35)]),
                        startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: size.height)))
                    if current || i == hovered {
                        ctx.stroke(Path(rect), with: .color(theme.primary.opacity(i == hovered ? 0.9 : 0.7)), lineWidth: 1)
                    }
                } else if theme.panelStyle == .hairline {
                    // Line-art variant: faint fill, hairline top edge, current step outlined.
                    ctx.fill(Path(rect), with: .color(theme.primary.opacity(current ? 0.16 : done ? 0.08 : 0.04)))
                    var top = Path()
                    top.move(to: CGPoint(x: rect.minX, y: rect.minY))
                    top.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                    ctx.stroke(top, with: .color(current ? theme.inZone : theme.primary.opacity(done ? 0.8 : 0.45)),
                               lineWidth: current ? 1.5 : 0.75)
                    if current { ctx.stroke(Path(rect), with: .color(theme.inZone.opacity(0.6)), lineWidth: 0.75) }
                } else {
                    let color = current ? theme.accent : theme.accent.opacity(done ? 0.55 : 0.22 + 0.4 * min(1, step.mid))
                    ctx.fill(Path(rect), with: .color(color))
                }
                x += w
            }
            // FTP line
            let ftpY = size.height * CGFloat(1 - 1 / peak)
            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: ftpY)); $0.addLine(to: CGPoint(x: size.width, y: ftpY)) },
                       with: .color(theme.dim), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            if let time {
                let px = size.width * CGFloat(min(1, Double(time) / total))
                ctx.stroke(Path { $0.move(to: CGPoint(x: px, y: 0)); $0.addLine(to: CGPoint(x: px, y: size.height)) },
                           with: .color(theme.primary), lineWidth: 2)
            }
        }
    }
}

/// Power trace for the last few minutes, with the target band behind it.
struct PowerGraph: View {
    @Environment(\.theme) private var theme
    let watts: [Int]
    var target: ClosedRange<Int>?
    var window = 300

    var body: some View {
        Canvas { ctx, size in
            let data = Array(watts.suffix(window))
            let top = Double(max((data.max() ?? 0), target?.upperBound ?? 0, 100)) * 1.15
            func y(_ w: Double) -> CGFloat { size.height * CGFloat(1 - w / top) }
            if let target {
                ctx.fill(Path(CGRect(x: 0, y: y(Double(target.upperBound)), width: size.width,
                                     height: y(Double(target.lowerBound)) - y(Double(target.upperBound)))),
                         with: .color(theme.inZone.opacity(0.15)))
            }
            guard data.count > 1 else { return }
            let dx = size.width / CGFloat(window - 1)
            let x0 = size.width - CGFloat(data.count - 1) * dx
            var line = Path()
            for (i, w) in data.enumerated() {
                let pt = CGPoint(x: x0 + CGFloat(i) * dx, y: y(Double(w)))
                i == 0 ? line.move(to: pt) : line.addLine(to: pt)
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: x0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [theme.accent.opacity(0.35), .clear]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(theme.accent), lineWidth: 2)
        }
    }
}

extension CGFloat {
    func clamped() -> CGFloat { Swift.min(1, Swift.max(0, self)) }
}

// MARK: - Buttons

struct HUDButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    var prominent = false   // filled with the accent colour
    var large: Bool?        // defaults to `prominent`; pass false for a filled button sized like the others

    func makeBody(configuration: Configuration) -> some View {
        let big = large ?? prominent
        // Solid, borderless buttons: accent fill for the main action, a soft accent tint otherwise.
        let radius = max(6, min(theme.cornerRadius, 10))
        return configuration.label
            .font(theme.labelFont(big ? 18 : 13).weight(.medium))
            .tracking(theme.labelTracking)
            .foregroundStyle(prominent ? theme.background : theme.accent)
            .padding(.horizontal, big ? 28 : 14)
            .padding(.vertical, big ? 14 : 8)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(prominent ? theme.accent : theme.accent.opacity(0.12))
            }
            .hoverHighlight(cornerRadius: radius)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

/// Elevation profile of one route loop, with an optional rider marker.
struct RouteProfile: View {
    @Environment(\.theme) private var theme
    let route: Route
    var distance: Double?   // metres ridden

    var body: some View {
        Canvas { ctx, size in
            let pts = route.profile
            let minAlt = pts.map(\.1).min() ?? 0
            let maxAlt = max(minAlt + 40, pts.map(\.1).max() ?? 0)   // keep flat roads looking flat
            func point(_ d: Double, _ alt: Double) -> CGPoint {
                CGPoint(x: size.width * CGFloat(d / route.length),
                        y: size.height * CGFloat(1 - (alt - minAlt) / (maxAlt - minAlt)) * 0.9 + size.height * 0.05)
            }
            var line = Path()
            for (i, p) in pts.enumerated() {
                i == 0 ? line.move(to: point(p.0, p.1)) : line.addLine(to: point(p.0, p.1))
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            // Same soft fade as the power chart: colour under the line, dissolving downwards.
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [theme.accent.opacity(0.28), theme.accent.opacity(0)]),
                                                 startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(theme.accent.opacity(0.8)), lineWidth: 1.5)

            if let distance {
                let d = distance.truncatingRemainder(dividingBy: route.length)
                let p = point(d, route.altitude(at: d))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(theme.primary))
            }
        }
    }
}

extension EnvironmentValues {
    /// True while rendering debug snapshots (ImageRenderer can't draw scroll views).
    @Entry var isSnapshot = false
}

/// A ScrollView that becomes a plain container when rendering snapshots.
struct HUDScroll<Content: View>: View {
    @Environment(\.isSnapshot) private var isSnapshot
    @ViewBuilder var content: Content

    var body: some View {
        if isSnapshot { VStack { content; Spacer(minLength: 0) } } else { ScrollView { content } }
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Hover

/// Minimal hover feedback: a faint tint of the text colour over the control
/// (lighter on dark themes, darker on light ones). No motion, no shadows.
struct HoverHighlight: ViewModifier {
    @Environment(\.theme) private var theme
    @State private var hovering = false
    var cornerRadius: CGFloat?

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius ?? theme.cornerRadius)
                    .fill(theme.primary.opacity(hovering ? 0.08 : 0))
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .pointingHandCursor()
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// Pointing-hand cursor while hovering. macOS 15 lets a view declare its pointer style, which
/// AppKit respects; older systems fall back to setting the cursor on every hover event.
struct PointingHandCursor: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        if #available(macOS 15.0, *) {
            content.pointerStyle(.link)
        } else {
            content.onContinuousHover { phase in
                switch phase {
                case .active: NSCursor.pointingHand.set()
                case .ended: NSCursor.arrow.set()
                }
            }
        }
        #else
        content.hoverEffect(.highlight)   // iPad pointer
        #endif
    }
}

extension View {
    func hoverHighlight(cornerRadius: CGFloat? = nil) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius))
    }

    func pointingHandCursor() -> some View {
        modifier(PointingHandCursor())
    }
}

/// `.plain` with hover and press feedback — for cards and custom controls.
struct HoverPlainButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .hoverHighlight(cornerRadius: cornerRadius)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Ink gauge

/// One ink line. The target is a bold stroke on it; live power is a small seal-red square.
struct InkGauge: View {
    @Environment(\.theme) private var theme
    let power: Int
    let target: ClosedRange<Int>?
    let ftp: Int

    private let seal: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            let (lo, hi) = scale
            let w = geo.size.width - seal
            let x: (Double) -> CGFloat = { seal / 2 + CGFloat(($0 - lo) / (hi - lo)).clamped() * w }
            ZStack(alignment: .leading) {
                Rectangle().fill(theme.primary.opacity(0.35)).frame(height: 1.5)
                if let target {
                    let x0 = x(Double(target.lowerBound)), x1 = x(Double(target.upperBound))
                    Rectangle().fill(theme.bandColor).frame(width: max(4, x1 - x0), height: 8).offset(x: x0)
                } else {
                    Rectangle().fill(theme.primary.opacity(0.6)).frame(width: 1.5, height: 16).offset(x: x(Double(ftp)))
                }
                // Red off target; on target it turns the band's green, edged in the background
                // colour so it still reads against the band.
                let onTarget = target?.contains(power) ?? false
                Rectangle()
                    .fill(onTarget ? theme.inZone : theme.markerColor)
                    .overlay(Rectangle().stroke(theme.background, lineWidth: onTarget ? 2.5 : 0))
                    .frame(width: seal, height: seal)
                    .offset(x: x(Double(power)) - seal / 2)
                    .animation(.linear(duration: 0.1), value: power)
                    .animation(.easeOut(duration: 0.25), value: onTarget)
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 30)
    }

    private var scale: (Double, Double) {
        if let target {
            let span = Double(max(target.upperBound - target.lowerBound, 20))
            return (max(0, Double(target.lowerBound) - span * 1.5), Double(target.upperBound) + span * 1.5)
        }
        return (0, Double(ftp) * 1.5)
    }
}

/// Area chart with the soft downward fade used across the app (power, elevation, heart rate).
struct FadeChart: View {
    let values: [Double]
    let color: Color
    var minSpan: Double = 1   // keeps near-flat data from being stretched into noise

    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1, let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, minSpan)
            let base = lo - span * 0.1, top = lo + span * 1.1
            let dx = size.width / CGFloat(values.count - 1)
            func y(_ v: Double) -> CGFloat { size.height * CGFloat(1 - (v - base) / (top - base)) }
            var line = Path()
            for (i, v) in values.enumerated() {
                let p = CGPoint(x: CGFloat(i) * dx, y: y(v))
                i == 0 ? line.move(to: p) : line.addLine(to: p)
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [color.opacity(0.3), color.opacity(0)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(color), lineWidth: 1.75)
        }
    }

    /// Averages long series down to ~`points` values so charts stay smooth and cheap.
    static func downsample(_ values: [Double], to points: Int = 300) -> [Double] {
        guard values.count > points else { return values }
        let size = Double(values.count) / Double(points)
        return (0..<points).map { i in
            let a = Int(Double(i) * size), b = max(a + 1, Int(Double(i + 1) * size))
            let slice = values[a..<min(b, values.count)]
            return slice.reduce(0, +) / Double(slice.count)
        }
    }
}
