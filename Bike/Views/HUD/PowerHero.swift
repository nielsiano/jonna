import SwiftUI

/// The big power panel. It observes the live power stream directly, so each trainer packet
/// redraws only this panel — the rest of the HUD updates once a second.
struct PowerHero: View {
    @ObservedObject var session: RideSession
    @ObservedObject var live: LiveMetrics
    let scale: CGFloat
    @Environment(\.theme) private var theme

    private var s: CGFloat { scale }
    private var watts: Int { live.power }
    private var zone: ZoneStatus { session.zone(for: watts) }
    private var powerZone: Int { session.zones.powerZone(watts: watts, ftp: session.ftp) }
    private var percentFTP: Int { session.ftp > 0 ? Int((Double(watts) / Double(session.ftp) * 100).rounded()) : 0 }
    private var wattsPerKg: Double { session.riderWeight > 0 ? Double(watts) / session.riderWeight : 0 }

    var body: some View {
        // Zone-fill themes paint the whole panel in the zone colour and draw on it in dark ink.
        let filled = theme.zoneFill && zone != .none
        let ink: Color? = filled ? theme.background : nil
        let zoneColor = ink ?? theme.color(for: zone)
        let hero = VStack(spacing: 6 * s) {
            HStack {
                HUDLabel(text: "Watt", size: 16 * s + 4, color: ink)
                Spacer()
                HUDLabel(
                    text: "Z\(powerZone) \(PowerMath.zoneNames[powerZone]) · \(percentFTP)% FTP · \(String(format: "%.1f", wattsPerKg)) W/kg",
                    size: 12 * s + 3, color: ink?.opacity(0.75) ?? theme.dim
                )
            }
            switch theme.powerGauge {
            case .ring:
                PowerRing(power: watts, target: session.targetRange, ftp: session.ftp, zone: zone) {
                    VStack(spacing: 0) {
                        powerNumber(size: 200 * s, color: zoneColor)
                        zoneText(scale: s, color: zoneColor)
                    }
                }
            case .orbit:
                PowerOrbit(power: watts, target: session.targetRange, ftp: session.ftp, zone: zone) {
                    VStack(spacing: 0) {
                        powerNumber(size: 190 * s, color: zoneColor)
                        zoneText(scale: s, color: zoneColor)
                    }
                }
            case .ink:
                Spacer(minLength: 0)
                powerNumber(size: 280 * s, color: zoneColor)
                zoneText(scale: s, color: zoneColor)
                Spacer(minLength: 0)
                InkGauge(power: watts, target: session.targetRange, ftp: session.ftp)
            case .bar:
                Spacer(minLength: 0)
                powerNumber(size: 260 * s, color: zoneColor)
                zoneText(scale: s, color: zoneColor)
                Spacer(minLength: 0)
                TargetGauge(power: watts, target: session.targetRange, ftp: session.ftp, zone: zone, ink: ink,
                            surface: filled ? theme.color(for: zone) : theme.panel)
            }
            HStack {
                if let target = session.targetRange {
                    HUDLabel(text: "Target \(target.lowerBound)–\(target.upperBound) W", size: 13 * s + 3, color: ink)
                } else {
                    HUDLabel(text: "FTP \(session.ftp) W", size: 13 * s + 3, color: theme.dim)
                }
                Spacer()
                HUDLabel(text: "Max \(session.maxPower) W", size: 13 * s + 3, color: ink?.opacity(0.75) ?? theme.dim)
            }
        }
        return Group {
            if filled {
                hero.padding(22 * s + 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: theme.cornerRadius).fill(theme.color(for: zone)))
            } else {
                hero.hudPanel(highlight: zone == .none ? nil : zoneColor, padding: 22 * s + 6)
            }
        }
        .animation(.easeOut(duration: 0.12), value: zone)
    }

    private func powerNumber(size: CGFloat, color: Color) -> some View {
        Text("\(watts)")
            .font(theme.numberFont(size))
            .foregroundStyle(color)
            .glow(color, theme, scale: 1.6)
            .contentTransition(.identity)   // swap digits instantly — no easing lag
            .lineLimit(1)
            .minimumScaleFactor(0.3)
    }

    @ViewBuilder
    private func zoneText(scale s: CGFloat, color: Color) -> some View {
        if let target = session.targetRange {
            Text(theme.label(zoneMessage(target)))
                .font(theme.labelFont(26 * s + 6))
                .tracking(theme.labelTracking * 2)
                .foregroundStyle(color)
                .glow(color, theme, scale: 0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private func zoneMessage(_ target: ClosedRange<Int>) -> String {
        switch zone {
        case .low: "Push +\(target.lowerBound - watts) W"
        case .high: "Ease off \(watts - target.upperBound) W"
        case .inZone: "On target"
        case .none: "Ready"
        }
    }

}
