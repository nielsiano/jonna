import SwiftUI

/// 270° ring gauge: target band, live power arc, FTP tick. Content (the big number) sits inside.
struct PowerRing<Content: View>: View {
    @Environment(\.theme) private var theme
    let power: Int
    let target: ClosedRange<Int>?
    let ftp: Int
    let zone: ZoneStatus
    @ViewBuilder var content: Content

    private let sweep = 0.75   // fraction of a full circle

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let line = max(6, d * 0.035)
            let color = theme.color(for: zone)

            ZStack {
                arc(0, 1).stroke(theme.stroke.opacity(0.35), style: StrokeStyle(lineWidth: line, lineCap: .round))
                ticks(diameter: d, line: line)
                if let target {
                    arc(fraction(target.lowerBound), fraction(target.upperBound))
                        .stroke(theme.inZone.opacity(0.35), style: StrokeStyle(lineWidth: line * 2.2, lineCap: .butt))
                }
                arc(0, fraction(power))
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .glow(color, theme, scale: 0.8)
                    .animation(.linear(duration: 0.1), value: power)   // just enough to glide between packets
                content
                    .padding(d * 0.12)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Scale tops out at whichever is larger: 150% FTP or 130% of the target ceiling.
    private var maxWatts: Double {
        max(Double(ftp) * 1.5, Double(target?.upperBound ?? 0) * 1.3, Double(power) * 1.05, 100)
    }

    private func fraction(_ watts: Int) -> Double { min(1, max(0, Double(watts) / maxWatts)) }

    private func arc(_ from: Double, _ to: Double) -> some Shape {
        Circle()
            .trim(from: from * sweep, to: max(from, to) * sweep)
            .rotation(.degrees(135))
    }

    private func ticks(diameter d: CGFloat, line: CGFloat) -> some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2
            func point(_ f: Double, _ radius: CGFloat) -> CGPoint {
                let a = Angle.degrees(135 + 270 * f).radians
                return CGPoint(x: c.x + CGFloat(cos(a)) * radius, y: c.y + CGFloat(sin(a)) * radius)
            }
            // minor ticks every 50 W
            var w = 50.0
            while w < maxWatts {
                let f = w / maxWatts
                var p = Path()
                p.move(to: point(f, r - line * 1.4))
                p.addLine(to: point(f, r - line * 2.0))
                ctx.stroke(p, with: .color(theme.dim.opacity(0.6)), lineWidth: 1)
                w += 50
            }
            // FTP tick
            let f = Double(ftp) / maxWatts
            var p = Path()
            p.move(to: point(f, r + line))
            p.addLine(to: point(f, r - line * 2.4))
            ctx.stroke(p, with: .color(theme.primary.opacity(0.8)), lineWidth: 2)
        }
        .frame(width: d, height: d)
    }
}
