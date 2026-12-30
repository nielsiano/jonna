import SwiftUI

/// Settings as a plain grouped list: section title, bordered box, one row per setting with
/// label + description on the left and the control right-aligned. System type throughout so it
/// reads cleanly in every theme; theme colours only.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.theme) private var theme
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("settingsTab") private var tab: Tab = .general

    enum Tab: String, CaseIterable { case general = "General", zones = "Zones", appearance = "Appearance" }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.primary)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(SettingsButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            SegmentedControl(selection: $tab, options: Tab.allCases.map { ($0, $0.rawValue) })
                .frame(width: 360)
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .leading)

            hairline

            Group {
                switch tab {
                case .general: generalTab
                case .zones: zonesTab
                case .appearance: appearanceTab
                }
            }
        }
        .sheetContainer(width: 600)
        .background(theme.background)
    }

    // MARK: - Tabs

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 28) {
            section("Rider") {
                row("FTP", detail: "Functional threshold power — sets all workout targets") {
                    ValueStepper(value: "\(settings.ftp) W") {
                        settings.ftp = max(80, settings.ftp - 5)
                    } plus: {
                        settings.ftp = min(600, settings.ftp + 5)
                    }
                }
                row("Weight", detail: "Used for W/kg and estimated speed") {
                    // Stored in kg; steps by one of whichever unit is shown.
                    let step = settings.units == .metric ? 1 : 1 / UnitSystem.poundsPerKg
                    ValueStepper(value: "\(Int(settings.units.weight(settings.riderWeight).rounded())) \(settings.units.weightUnit)") {
                        settings.riderWeight = max(35, settings.riderWeight - step)
                    } plus: {
                        settings.riderWeight = min(150, settings.riderWeight + step)
                    }
                }
                row("Units", detail: "Distance, speed, elevation and weight") {
                    SegmentedControl(selection: $settings.units,
                                     options: [(.metric, "Metric"), (.imperial, "Imperial")])
                        .frame(width: 210)
                }
            }

            section("Riding") {
                toggleRow("ERG mode", detail: "Trainer holds the target power in workouts", isOn: $settings.ergMode)
                toggleRow("Auto-pause", detail: "Pause the clock when you stop pedalling", isOn: $settings.autoPause)
                toggleRow("Sound cues", detail: "Beeps before each workout step and on laps", isOn: $settings.soundCues)
                row("Power display", detail: "Averaging on the big number") {
                    SegmentedControl(selection: $settings.powerSmoothing,
                                     options: [(0.0, "Instant"), (1.0, "1 s"), (3.0, "3 s")])
                        .frame(width: 210)
                }
                #if os(macOS)
                row("ANT+ network key", detail: ANT.parseKey(settings.antNetworkKey) == nil
                    ? "For an ANT+ USB stick · free from thisisant.com"
                    : "Key added · USB stick ready") {
                    TextField("16 hex digits", text: $settings.antNetworkKey)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13).monospaced())
                        .foregroundStyle(theme.primary)
                        .padding(.horizontal, 10)
                        .frame(width: 210, height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.primary.opacity(0.07)))
                }
                #endif
            }
        }
        .padding(24)
    }

    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Appearance")
                row("Mode", detail: "Follow macOS, or always light or dark") {
                    SegmentedControl(selection: $settings.appearance,
                                     options: [("system", "System"), ("light", "Light"), ("dark", "Dark")])
                        .frame(width: 210)
                }
                HStack(spacing: 12) {
                    ForEach(Themes.all) { themeOption($0) }
                }
            }
        }
        .padding(24)
    }

    private var zonesTab: some View {
        VStack(alignment: .leading, spacing: 28) {
            section("Power zones") {
                ForEach(1...7, id: \.self) { z in
                    let range = settings.zones.powerRange(z)
                    let watts = { (pct: Int) in Int((Double(settings.ftp) * Double(pct) / 100).rounded()) }
                    let detail = range.high.map { "\(range.low)–\($0)% of FTP · \(watts(range.low))–\(watts($0)) W" }
                        ?? "Above \(range.low - 1)% of FTP · \(watts(range.low))+ W"
                    row("Z\(z) \(Zones.powerNames[z - 1])", detail: detail) {
                        if z < 7 {
                            ValueStepper(value: "\(settings.zones.powerBounds[z - 1])%") {
                                settings.zones.setPowerBound(z - 1, to: settings.zones.powerBounds[z - 1] - 1)
                            } plus: {
                                settings.zones.setPowerBound(z - 1, to: settings.zones.powerBounds[z - 1] + 1)
                            }
                        }
                    }
                }
                resetRow("Coggan's seven zones, from your FTP") {
                    settings.zones.powerBounds = Zones.defaultPowerBounds
                }
            }

            section("Heart-rate zones") {
                row("Threshold heart rate", detail: "Roughly your average over a hard 30-minute effort; zones are a share of it") {
                    ValueStepper(value: "\(settings.zones.thresholdHR) bpm") {
                        settings.zones.thresholdHR = max(100, settings.zones.thresholdHR - 1)
                    } plus: {
                        settings.zones.thresholdHR = min(220, settings.zones.thresholdHR + 1)
                    }
                }
                ForEach(1...7, id: \.self) { z in
                    let range = settings.zones.heartRange(z)
                    let bpm = settings.zones.bpm
                    let detail = z == 1 ? "Below \(range.high!)% of threshold · up to \(bpm(range.high!) - 1) bpm"
                        : range.high.map { "\(range.low)–\($0)% of threshold · \(bpm(range.low))–\(bpm($0) - 1) bpm" }
                        ?? "From \(range.low)% of threshold · \(bpm(range.low))+ bpm"
                    row("Z\(z) \(Zones.heartNames[z - 1])", detail: detail) {
                        if z > 1 {
                            ValueStepper(value: "from \(settings.zones.heartBounds[z - 2])%") {
                                settings.zones.setHeartBound(z - 2, to: settings.zones.heartBounds[z - 2] - 1)
                            } plus: {
                                settings.zones.setHeartBound(z - 2, to: settings.zones.heartBounds[z - 2] + 1)
                            }
                        }
                    }
                }
                resetRow("Friel's seven zones from threshold, as on intervals.icu") {
                    settings.zones.heartBounds = Zones.defaultHeartBounds
                }
            }
        }
        .padding(24)
    }

    private func resetRow(_ detail: String, action: @escaping () -> Void) -> some View {
        row("Defaults", detail: detail) {
            Button("Reset", action: action).buttonStyle(SettingsButtonStyle())
        }
    }

    // MARK: - Building blocks

    private var hairline: some View {
        Rectangle().fill(theme.stroke).frame(height: 1)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(theme.primary)
            .padding(.bottom, 2)
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(title)
            VStack(spacing: 0) { content() }
        }
    }

    private func row<C: View>(_ title: String, detail: String, onTap: (() -> Void)? = nil,
                              @ViewBuilder control: () -> C) -> some View {
        SettingsRow(title: title, detail: detail, onTap: onTap, control: control())
    }

    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        // The whole row toggles; switches use system green so "on" reads clearly in every theme.
        row(title, detail: detail, onTap: { isOn.wrappedValue.toggle() }) {
            Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.green)
                .allowsHitTesting(false)   // the row handles the click, so it never fires twice
        }
    }

    private func themeOption(_ t: Theme) -> some View {
        let selected = t.id == settings.themeID
        return Button { settings.themeID = t.id } label: {
            VStack(alignment: .leading, spacing: 10) {
                ThemeSwatch().environment(\.theme, Themes.named(t.id, dark: colorScheme == .dark))
                HStack(spacing: 6) {
                    Circle()
                        .strokeBorder(selected ? theme.accent : theme.dim, lineWidth: selected ? 4 : 1)
                        .frame(width: 12, height: 12)
                    Text(t.name).font(.system(size: 12, weight: .medium)).foregroundStyle(theme.primary)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 8).stroke(theme.accent, lineWidth: 1.5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverPlainButtonStyle(cornerRadius: 8))
    }
}

/// One settings row. Hover tints a background that bleeds a little past the text, so the text
/// itself stays flush with the section titles. Rows with `onTap` are clickable end to end.
struct SettingsRow<Control: View>: View {
    @Environment(\.theme) private var theme
    @State private var hovering = false
    let title: String
    let detail: String
    let onTap: (() -> Void)?
    let control: Control

    private let bleed: CGFloat = 12

    var body: some View {
        let content = HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.primary)
                Text(detail).font(.system(size: 12)).foregroundStyle(theme.dim)
            }
            Spacer(minLength: 16)
            control
        }
        .padding(.vertical, 10)
        .padding(.horizontal, bleed)
        .background(RoundedRectangle(cornerRadius: 8).fill(theme.primary.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .padding(.horizontal, -bleed)

        if let onTap {
            content.onTapGesture(perform: onTap).pointingHandCursor()
        } else {
            content
        }
    }
}

/// Compact − value + control in one bordered pill.
struct ValueStepper: View {
    @Environment(\.theme) private var theme
    let value: String
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", action: minus)
            Text(value)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(theme.primary)
                .frame(minWidth: 64)
                .padding(.horizontal, 4)
                .fixedSize()
            button("plus", action: plus)
        }
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.stroke.opacity(0.6)))
    }

    private func button(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.label)
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverPlainButtonStyle(cornerRadius: 6))
    }
}

/// Small flat button used in sheet headers (Settings, History).
struct SettingsButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(prominent ? theme.background : theme.primary)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 6).fill(prominent ? theme.accent : theme.stroke.opacity(0.6)))
            .hoverHighlight(cornerRadius: 6)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A small, honest sample of the theme: its background, a panel and a zone-coloured number.
/// A miniature of the real ride screen in this theme, built from the actual HUD components
/// at a fixed sample value, then scaled down to fit the card.
private struct ThemeSwatch: View {
    @Environment(\.theme) private var theme

    private let base = CGSize(width: 420, height: 250)
    private let power = 248
    private let target = 238...262
    private let ftp = 250

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / base.width
            miniHUD
                .frame(width: base.width, height: base.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: base.height * scale, alignment: .topLeading)
        }
        .aspectRatio(base.width / base.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .allowsHitTesting(false)
    }

    private var miniHUD: some View {
        ZStack {
            HUDBackground()
            HStack(spacing: 10) {
                hero.frame(width: 250)
                VStack(spacing: 10) {
                    MetricView(label: "Time", value: "42:10", size: 30)
                    MetricView(label: "Avg", value: "231", unit: "W", size: 30)
                }
            }
            .padding(12)
        }
    }

    private var hero: some View {
        let filled = theme.zoneFill
        let ink: Color? = filled ? theme.background : nil
        let color = ink ?? theme.inZone
        let number = Text("\(power)").font(theme.numberFont(filled ? 76 : 70)).foregroundStyle(color)
            .glow(color, theme, scale: 1.2)
        let content = VStack(spacing: 6) {
            HUDLabel(text: "Watt", size: 12, color: ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            switch theme.powerGauge {
            case .ring:
                PowerRing(power: power, target: target, ftp: ftp, zone: .inZone) { number.minimumScaleFactor(0.5) }
            case .orbit:
                PowerOrbit(power: power, target: target, ftp: ftp, zone: .inZone) { number.minimumScaleFactor(0.5) }
            case .bar:
                Spacer(minLength: 0)
                number
                Spacer(minLength: 0)
                TargetGauge(power: power, target: target, ftp: ftp, zone: .inZone, ink: ink,
                            surface: filled ? theme.inZone : theme.panel)
            case .ink:
                Spacer(minLength: 0)
                number
                Spacer(minLength: 0)
                InkGauge(power: power, target: target, ftp: ftp)
            }
        }
        return Group {
            if filled {
                content.padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: theme.cornerRadius).fill(theme.inZone))
            } else {
                content.hudPanel(highlight: theme.inZone, padding: 14)
            }
        }
    }
}

/// Segmented control: a soft track with a solid pill that slides to the selected option.
struct SegmentedControl<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    @Binding var selection: Value
    let options: [(Value, String)]
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (value, title) = options[i]
                let selected = value == selection
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selection = value }
                } label: {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selected ? theme.background : theme.label)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(theme.primary)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.primary.opacity(0.07)))
    }
}
