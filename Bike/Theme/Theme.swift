import SwiftUI

/// How HUD panels are framed.
enum PanelStyle {
    case brackets   // sci-fi corner brackets
    case rounded    // filled rounded cards
    case outline    // thin rounded outline
    case plain      // no frame at all
    case hairline   // no fill, thin top rule with a node dot
    case rule       // no box — a single thin rule above each section
}

/// How the hero power number is visualised.
enum PowerGaugeStyle {
    case ring   // arc gauge around the number
    case bar    // horizontal bar under the number
    case orbit  // thin full circle with node dots
    case ink    // one ink line; target as a bold stroke, power as a seal-red square
}

/// Everything visual lives here. To add a look, add a new `Theme` in Themes.swift
/// and append it to `Themes.all` — no view code needs to change.
struct Theme: Identifiable {
    let id: String
    let name: String

    // Colors
    var background: Color
    var backgroundGlow: Color
    var panel: Color
    var stroke: Color
    var primary: Color      // big numbers
    var accent: Color       // highlights, progress, brackets
    var label: Color        // metric labels
    var dim: Color          // units, secondary text
    var low: Color          // under target
    var inZone: Color       // on target
    var high: Color         // over target

    // Typography
    var fontDesign: Font.Design = .monospaced
    var numberWeight: Font.Weight = .bold
    var labelWeight: Font.Weight = .semibold
    var labelTracking: CGFloat = 2
    var uppercaseLabels = true
    var labelScale: CGFloat = 1   // >1 for themes built for reading at a distance

    // Effects
    var powerGauge: PowerGaugeStyle = .ring
    var glowRadius: CGFloat = 8
    var panelStyle: PanelStyle = .brackets
    var cornerRadius: CGFloat = 4
    var showGrid = true
    var showScanlines = false
    var progressSegments = 40   // 0 = continuous bar
    var progressHairline = false   // thin line with a node dot instead of a bar
    var showHairlines = false      // sparse vertical hairlines in the background
    var zoneFill = false           // power panel turns solid zone colour (blue/green/red)
    var targetBand: Color?         // colour of the target range on gauges; defaults to inZone
    var marker: Color?             // live-power marker on gauges; defaults to accent

    func numberFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: numberWeight, design: fontDesign).monospacedDigit()
    }

    func labelFont(_ size: CGFloat = 12) -> Font {
        .system(size: size * labelScale, weight: labelWeight, design: fontDesign)
    }

    func label(_ text: String) -> String {
        uppercaseLabels ? text.uppercased() : text
    }

    var bandColor: Color { targetBand ?? inZone }
    var markerColor: Color { marker ?? accent }

    func color(for zone: ZoneStatus) -> Color {
        switch zone {
        case .none: primary
        case .low: low
        case .inZone: inZone
        case .high: high
        }
    }
}

extension EnvironmentValues {
    @Entry var theme: Theme = Themes.wout
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    /// Soft neon glow, scaled by the theme. No-op for themes with glowRadius 0.
    func glow(_ color: Color, _ theme: Theme, scale: CGFloat = 1) -> some View {
        shadow(color: theme.glowRadius > 0 ? color.opacity(0.75) : .clear, radius: theme.glowRadius * scale)
    }
}
