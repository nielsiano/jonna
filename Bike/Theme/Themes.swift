import SwiftUI

enum Themes {
    static let carbon = Theme(
        id: "carbon",
        name: "Carbon",
        background: Color.black,
        backgroundGlow: Color.white.opacity(0.04),
        panel: Color(hex: 0x16161A),
        stroke: Color.white.opacity(0.12),
        primary: Color.white,
        accent: Color.white,
        label: Color.white.opacity(0.55),
        dim: Color.white.opacity(0.4),
        low: Color(hex: 0x0A84FF),
        inZone: Color(hex: 0x30D158),
        high: Color(hex: 0xFF453A),
        fontDesign: .rounded,
        numberWeight: .semibold,
        labelTracking: 0.5,
        uppercaseLabels: false,
        powerGauge: .bar,
        glowRadius: 0,
        panelStyle: .rounded,
        cornerRadius: 18,
        showGrid: false,
        progressSegments: 0
    )

    /// Monochrome, ultra-thin "corporate future" look: black, ivory hairlines, sage green when on target.
    static let monolith = Theme(
        id: "monolith",
        name: "Monolith",
        background: Color.black,
        backgroundGlow: Color(hex: 0xE8D9B5, opacity: 0.05),
        panel: Color.clear,
        stroke: Color(hex: 0xF2EEE6, opacity: 0.22),
        primary: Color(hex: 0xF2EEE6),
        accent: Color(hex: 0xE8E2D4),
        label: Color(hex: 0xF2EEE6, opacity: 0.55),
        dim: Color(hex: 0xF2EEE6, opacity: 0.35),
        low: Color(hex: 0x8FA3B8),
        inZone: Color(hex: 0x9FD3A2),             // sage green — on target
        high: Color(hex: 0xD9553F),
        fontDesign: .default,
        numberWeight: .ultraLight,
        labelWeight: .regular,
        labelTracking: 3.5,
        powerGauge: .orbit,
        glowRadius: 0,
        panelStyle: .hairline,
        cornerRadius: 0,
        showGrid: false,
        progressSegments: 0,
        progressHairline: true,
        showHairlines: true,
        targetBand: Color(hex: 0x8DB48F)
    )

    /// Built for reading from the saddle: flat surfaces, bold numerals, larger plain labels,
    /// and the power panel filled with the zone colour so status reads from across the room.
    static let clear = Theme(
        id: "clear",
        name: "Clear",
        background: Color(hex: 0x121212),
        backgroundGlow: Color.clear,
        panel: Color(hex: 0x1F1F1F),
        stroke: Color(hex: 0x3A3A3A),
        primary: Color.white,
        accent: Color(hex: 0xFFD21F),
        label: Color(hex: 0xBDBDBD),
        dim: Color(hex: 0x8C8C8C),
        low: Color(hex: 0x4C8DFF),
        inZone: Color(hex: 0x2FD66B),
        high: Color(hex: 0xFF5A47),
        fontDesign: .default,
        numberWeight: .bold,
        labelWeight: .medium,
        labelTracking: 0,
        uppercaseLabels: false,
        labelScale: 1.2,
        powerGauge: .bar,
        glowRadius: 0,
        panelStyle: .rounded,
        cornerRadius: 6,
        showGrid: false,
        progressSegments: 0,
        zoneFill: true
    )

    /// Minimal: dark ink on warm paper, generous space, large light numerals and a single red
    /// accent. Sections are marked by a single rule instead of boxes.
    static let wout = Theme(
        id: "wout",
        name: "Wout",
        background: Color(hex: 0x141412),
        backgroundGlow: Color.clear,
        panel: Color.clear,
        stroke: Color(hex: 0xEDE8DD, opacity: 0.16),
        primary: Color(hex: 0xEDE8DD),
        accent: Color(hex: 0xEDE8DD),             // ink does the work…
        label: Color(hex: 0xEDE8DD, opacity: 0.6),
        dim: Color(hex: 0xEDE8DD, opacity: 0.42),
        low: Color(hex: 0x86A2CC),                // ai indigo
        inZone: Color(hex: 0xA8C485),             // matcha
        high: Color(hex: 0xE0614E),
        fontDesign: .default,
        numberWeight: .light,
        labelWeight: .regular,
        labelTracking: 0.5,
        uppercaseLabels: false,
        labelScale: 1.15,
        powerGauge: .ink,
        glowRadius: 0,
        panelStyle: .rule,
        cornerRadius: 2,
        showGrid: false,
        progressSegments: 0,
        marker: Color(hex: 0xE5483A)              // …vermilion only for the seal on the gauge
    )

    static let all = [wout, clear, carbon, monolith]

    // MARK: Light variants — same id and character, palettes tuned for a bright screen.

    static let clearLight: Theme = {
        var t = clear
        t.background = Color(hex: 0xF3F3F1)
        t.panel = .white
        t.stroke = Color(hex: 0xDCDCD8)
        t.primary = Color(hex: 0x141414)
        t.accent = Color(hex: 0x141414)        // yellow text is unreadable on white
        t.label = Color(hex: 0x5C5C5C)
        t.dim = Color(hex: 0x7A7A7A)
        t.low = Color(hex: 0x1F66E5)
        t.inZone = Color(hex: 0x179A48)
        t.high = Color(hex: 0xD6392A)
        return t
    }()

    static let carbonLight: Theme = {
        var t = carbon
        t.background = Color(hex: 0xF2F2F7)
        t.backgroundGlow = .clear
        t.panel = .white
        t.stroke = Color.black.opacity(0.1)
        t.primary = .black
        t.accent = .black
        t.label = Color.black.opacity(0.55)
        t.dim = Color.black.opacity(0.45)
        t.low = Color(hex: 0x007AFF)
        t.inZone = Color(hex: 0x248A3D)
        t.high = Color(hex: 0xD70015)
        return t
    }()

    static let monolithLight: Theme = {
        var t = monolith
        t.background = Color(hex: 0xECE9E2)     // paper
        t.backgroundGlow = .clear
        t.stroke = Color(hex: 0x141414, opacity: 0.2)
        t.primary = Color(hex: 0x141414)
        t.accent = Color(hex: 0x141414)
        t.label = Color(hex: 0x141414, opacity: 0.6)
        t.dim = Color(hex: 0x141414, opacity: 0.45)
        t.low = Color(hex: 0x3F5F82)
        t.inZone = Color(hex: 0x3E7D45)
        t.high = Color(hex: 0xB0331F)
        t.targetBand = Color(hex: 0x5E8F62)
        return t
    }()

    static let woutLight: Theme = {
        var t = wout
        t.background = Color(hex: 0xF3EFE6)       // warm paper
        t.stroke = Color(hex: 0x1C1B18, opacity: 0.14)
        t.primary = Color(hex: 0x1C1B18)
        t.accent = Color(hex: 0x1C1B18)
        t.marker = Color(hex: 0xC8372B)
        t.label = Color(hex: 0x1C1B18, opacity: 0.6)
        t.dim = Color(hex: 0x1C1B18, opacity: 0.45)
        t.low = Color(hex: 0x2F5486)
        t.inZone = Color(hex: 0x4F7A2C)
        t.high = Color(hex: 0xB8321F)
        return t
    }()

    static func named(_ id: String, dark: Bool = true) -> Theme {
        let base = all.first { $0.id == id } ?? wout
        guard !dark else { return base }
        switch base.id {
        case clear.id: return clearLight
        case carbon.id: return carbonLight
        case monolith.id: return monolithLight
        case wout.id: return woutLight
        default: return base
        }
    }
}
