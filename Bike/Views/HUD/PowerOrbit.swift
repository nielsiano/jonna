import SwiftUI

/// Minimal orbit gauge: a hairline circle, open nodes at the target bounds,
/// a filled node for live power and a small triangle at FTP. Content sits inside.
struct PowerOrbit<Content: View>: View {
    @Environment(\.theme) private var theme
    let power: Int
    let target: ClosedRange<Int>?
    let ftp: Int
    let zone: ZoneStatus
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let r = d / 2 - 10
            let color = theme.color(for: zone)

            ZStack {
                Circle().stroke(theme.stroke, lineWidth: 0.75).frame(width: r * 2, height: r * 2)
                Circle().stroke(theme.stroke.opacity(0.4), lineWidth: 0.5).frame(width: r * 1.7, height: r * 1.7)
                ticks(radius: r)

                if let target {
                    let band = theme.bandColor
                    let arc = Circle()
                        .trim(from: fraction(target.lowerBound), to: fraction(target.upperBound))
                        .rotation(.degrees(-90))
                    // Wide translucent band with a crisp centre line — easy to find at a glance.
                    arc.stroke(band.opacity(0.28), style: StrokeStyle(lineWidth: 18, lineCap: .butt))
                        .frame(width: r * 2, height: r * 2)
                    arc.stroke(band, lineWidth: 2)
                        .frame(width: r * 2, height: r * 2)
                    node(at: fraction(target.lowerBound), radius: r, size: 10, filled: false, color: band)
                    node(at: fraction(target.upperBound), radius: r, size: 10, filled: false, color: band)
                }

                // FTP marker: small triangle just outside the orbit
                Triangle()
                    .fill(theme.dim)
                    .frame(width: 8, height: 7)
                    .rotationEffect(.degrees(180))
                    .offset(y: -(r + 10))
                    .rotationEffect(.degrees(360 * fraction(ftp)))

                // Live power: a filled node with a halo, connected to the centre by a hairline
                Path { p in
                    p.move(to: .zero)
                    p.addLine(to: CGPoint(x: 0, y: -r))
                }
                .stroke(color.opacity(0.35), lineWidth: 0.5)
                .frame(width: 0, height: 0)
                .rotationEffect(.degrees(360 * fraction(power)))
                node(at: fraction(power), radius: r, size: 16, filled: false, color: color)
                node(at: fraction(power), radius: r, size: 7, filled: true, color: color)

                content.padding(d * 0.16)
            }
            .animation(.linear(duration: 0.1), value: power)   // just enough to glide between packets
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// One full turn = 130% FTP (or more if the target or power needs it).
    private var maxWatts: Double {
        max(Double(ftp) * 1.3, Double(target?.upperBound ?? 0) * 1.2, Double(power) * 1.05, 100)
    }

    private func fraction(_ watts: Int) -> Double { min(0.999, max(0, Double(watts) / maxWatts)) }

    private func node(at f: Double, radius r: CGFloat, size: CGFloat, filled: Bool, color: Color) -> some View {
        Group {
            if filled {
                Circle().fill(color)
            } else {
                Circle().fill(theme.background).overlay(Circle().stroke(color, lineWidth: 1))
            }
        }
        .frame(width: size, height: size)
        .offset(y: -r)
        .rotationEffect(.degrees(360 * f))
    }

    private func ticks(radius r: CGFloat) -> some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            var w = 50.0
            while w < maxWatts {
                let a = Angle.degrees(360 * w / maxWatts - 90).radians
                let major = Int(w) % 100 == 0
                let p = CGPoint(x: c.x + CGFloat(cos(a)) * (r + 6), y: c.y + CGFloat(sin(a)) * (r + 6))
                let dot = major ? 2.5 : 1.5
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - dot / 2, y: p.y - dot / 2, width: dot, height: dot)),
                         with: .color(theme.dim))
                w += 50
            }
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}
