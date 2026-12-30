import SwiftUI
import ImageIO
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

/// Post-ride summary; also used as the detail pane in History.
struct RideSummaryView: View {
    let ride: RideRecord
    var onDone: (() -> Void)?

    @Environment(\.theme) private var theme
    @State private var exportMessage: String?

    var body: some View {
        ZStack {
            HUDBackground()
            GeometryReader { geo in
                HUDScroll {
                    RideSummaryContent(ride: ride, exportMessage: $exportMessage, onDone: onDone)
                        .padding(.horizontal, max(28, geo.size.width * 0.04))
                        .padding(.vertical, 28)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct RideSummaryContent: View {
    let ride: RideRecord
    @Binding var exportMessage: String?
    var onDone: (() -> Void)?
    var forImage = false   // the shareable PNG: no buttons or messages
    @Environment(\.units) private var units
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: AppSettings
    @State private var fitFile: URL?   // iOS share sheet; built once per ride, not on every render
    @State private var imageFile: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 12) {
                        Text(ride.title).font(theme.numberFont(30)).foregroundStyle(theme.accent).glow(theme.accent, theme)
                        // the seal: this ride is done
                        Rectangle().fill(theme.markerColor).frame(width: 11, height: 11)
                    }
                    HUDLabel(text: ride.start.formatted(date: .complete, time: .shortened), color: theme.dim)
                }
                Spacer()
                if !forImage { actions }
            }
            if let exportMessage, !forImage {
                Text(exportMessage).font(theme.labelFont(12)).foregroundStyle(theme.inZone)
            }

            let tile: CGFloat = 40
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    MetricView(label: "Time", value: Fmt.clock(ride.movingTime), size: tile)
                    MetricView(label: "Distance", value: units.distanceText(ride.distanceKm), unit: units.distanceUnit, size: tile,
                               footnote: ride.elevationGain > 0 ? "↑ \(units.elevationLabel(Double(ride.elevationGain)))" : nil)
                    MetricView(label: "Avg", value: "\(ride.avgPower)", unit: "W", size: tile)
                    MetricView(label: "NP", value: ride.normalizedPower.map(String.init) ?? "--", unit: "W", size: tile)
                }
                GridRow {
                    MetricView(label: "TSS", value: "\(ride.tss)", size: tile,
                               footnote: ride.intensityFactor.map { String(format: "IF %.2f", $0) })
                    MetricView(label: "Speed", value: units.speedText(ride.avgSpeedKmh), unit: units.speedUnit, size: tile,
                               footnote: "max \(units.speedText(ride.maxSpeedKmh)) · \(ride.kcal) kcal")
                    MetricView(label: "Max", value: "\(ride.maxPower)", unit: "W", size: tile,
                               footnote: String(format: "%.1f W/kg avg", Double(ride.avgPower) / ride.riderWeight))
                    MetricView(label: "Heart rate", value: ride.avgHeartRate.map(String.init) ?? "--", unit: "bpm", size: tile,
                               footnote: [ride.maxHeartRate.map { "max \($0)" },
                                          ride.avgCadence.map { "\($0) rpm avg" }].compactMap { $0 }.joined(separator: " · ").nilIfEmpty)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                HUDLabel(text: "Power")
                FadeChart(values: FadeChart.downsample(ride.watts.map(Double.init)), color: theme.primary, minSpan: 50)
                    .frame(height: 160)
            }
            .hudPanel()
            .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    zonesPanel
                    if ride.samples.contains(where: { $0.heartRate != nil }) { heartZonesPanel }
                }
                VStack(spacing: 12) {
                    let alts = ride.samples.compactMap(\.altitude)
                    if alts.count > 1 {
                        chartPanel("Elevation · ↑ \(units.elevationLabel(Double(ride.elevationGain)))", values: alts, color: theme.primary, minSpan: 30)
                    }
                    let hrs = ride.samples.compactMap(\.heartRate).map(Double.init)
                    if hrs.count > 1 {
                        chartPanel("Heart rate · avg \(ride.avgHeartRate ?? 0) bpm", values: hrs,
                                   color: ZonePalette.color(zone: 5, dark: colorScheme == .dark), minSpan: 20)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .fixedSize(horizontal: false, vertical: true)

            if let ftp = ride.estimatedFTP, ride.isRampTest || ftp > settings.ftp {
                HStack {
                    HUDLabel(text: ride.isRampTest ? "Ramp test result" : "New best 20 min")
                    Text("Estimated FTP \(ftp) W").font(theme.numberFont(20)).foregroundStyle(theme.inZone)
                    Text("now \(settings.ftp) W").font(theme.labelFont(12)).foregroundStyle(theme.dim)
                    Spacer()
                    if ftp != settings.ftp, !forImage {
                        Button("Set as FTP") { settings.ftp = ftp }.buttonStyle(HUDButtonStyle())
                    }
                }
                .hudPanel(highlight: theme.inZone)
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HUDLabel(text: "Best efforts")
                    ForEach(ride.bestEfforts, id: \.label) { e in
                        HStack {
                            Text(e.label).font(theme.labelFont(13)).foregroundStyle(theme.dim)
                            Spacer()
                            Text("\(e.watts) W").font(theme.numberFont(18)).foregroundStyle(theme.primary)
                            Text(String(format: "%.1f W/kg", Double(e.watts) / ride.riderWeight))
                                .font(theme.labelFont(11)).foregroundStyle(theme.dim).frame(width: 70, alignment: .trailing)
                        }
                    }
                }
                .hudPanel()

                let laps = ride.lapRanges
                if laps.count > 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        HUDLabel(text: "Laps")
                        ForEach(Array(laps.enumerated()), id: \.offset) { i, range in
                            let w = ride.watts[range]
                            HStack {
                                Text("Lap \(i + 1)").font(theme.labelFont(13)).foregroundStyle(theme.dim)
                                Spacer()
                                Text(Fmt.clock(range.count)).font(theme.numberFont(16)).foregroundStyle(theme.primary)
                                Text(units.speedLabel(ride.distanceKm(in: range) / Double(range.count) * 3600))
                                    .font(theme.numberFont(14)).foregroundStyle(theme.dim).frame(width: 100, alignment: .trailing)
                                Text("\(w.reduce(0, +) / max(1, w.count)) W")
                                    .font(theme.numberFont(16)).foregroundStyle(theme.accent).frame(width: 80, alignment: .trailing)
                            }
                        }
                    }
                    .hudPanel()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        #if os(iOS)
        .task(id: ride.id) {
            fitFile = RideExport.temporaryFIT(ride)
            imageFile = summaryPNG.flatMap { RideExport.temporaryPNG($0, for: ride) }
        }
        #endif
    }

    @ViewBuilder
    private var actions: some View {
        #if os(macOS)
        Button("Save image…") { summaryPNG.map { RideExport.savePNG($0, for: ride) } }.buttonStyle(HUDButtonStyle())
        Button("Export TCX…") { RideExport.saveTCX(ride) }.buttonStyle(HUDButtonStyle())
        Button("Upload to Strava") { exportMessage = RideExport.sendToStrava(ride) }.buttonStyle(HUDButtonStyle())
        #else
        if let file = imageFile {
            ShareLink(item: file) { Text("Share image") }.buttonStyle(HUDButtonStyle())
        }
        if let file = fitFile {
            ShareLink(item: file) { Text("Export FIT") }.buttonStyle(HUDButtonStyle())
        }
        Link("Strava upload", destination: RideExport.stravaUpload).buttonStyle(HUDButtonStyle())
        #endif
        if let onDone {
            Button("Done", action: onDone).buttonStyle(HUDButtonStyle(prominent: true, large: false)).keyboardShortcut(.defaultAction)
        }
    }

    @MainActor
    private var summaryPNG: Data? {
        Self.png(for: ride, settings: settings, theme: theme, units: units, colorScheme: colorScheme)
    }

    /// The summary as a 2× PNG in the given theme, without buttons, for sharing.
    @MainActor
    static func png(for ride: RideRecord, settings: AppSettings, theme: Theme, units: UnitSystem,
                    colorScheme: ColorScheme) -> Data? {
        let content = VStack(spacing: 20) {
            RideSummaryContent(ride: ride, exportMessage: .constant(nil), forImage: true)
            HStack { Spacer(); LogoStamp() }
        }
        .padding(40)
        .frame(width: 1280)
        .background(HUDBackground())
        .environmentObject(settings)
        .environment(\.theme, theme)
        .environment(\.units, units)
        .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

extension RideSummaryContent {
    /// Time spent in each power zone (the rider's zones from Settings).
    var zonesPanel: some View {
        let seconds = (1...7).map { z in ride.watts.filter { settings.zones.powerZone(watts: $0, ftp: ride.ftp) == z }.count }
        return zoneBars("Time in power zones", names: Zones.powerNames, seconds: seconds, palette: Array(1...7))
    }

    /// Time spent in each heart-rate zone.
    var heartZonesPanel: some View {
        let zones = ride.samples.compactMap { $0.heartRate.flatMap(settings.zones.heartZone) }
        let seconds = (1...7).map { z in zones.filter { $0 == z }.count }
        return zoneBars("Time in heart-rate zones", names: Zones.heartNames, seconds: seconds, palette: Array(1...7))
    }

    /// Soft pastel bars that fade to the right, one per zone.
    func zoneBars(_ title: String, names: [String], seconds: [Int], palette: [Int]) -> some View {
        let total = max(1, seconds.reduce(0, +))
        let longest = max(1, seconds.max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HUDLabel(text: title)
            ForEach(1...names.count, id: \.self) { z in
                let s = seconds[z - 1]
                let color = ZonePalette.color(zone: palette[z - 1], dark: colorScheme == .dark)
                HStack(spacing: 12) {
                    Text("Z\(z) \(names[z - 1])")
                        .font(theme.labelFont(12)).foregroundStyle(theme.label)
                        .frame(width: 140, alignment: .leading)
                    GeometryReader { geo in
                        Capsule()
                            .fill(LinearGradient(colors: [color, color.opacity(0.35)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(s > 0 ? 6 : 0, geo.size.width * CGFloat(s) / CGFloat(longest)), height: 10)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(height: 14)
                    Text(Fmt.clock(s)).font(theme.labelFont(12).monospacedDigit()).foregroundStyle(theme.primary)
                        .frame(width: 56, alignment: .trailing)
                    Text("\(Int((Double(s) / Double(total) * 100).rounded()))%")
                        .font(theme.labelFont(12).monospacedDigit()).foregroundStyle(theme.dim)
                        .frame(width: 40, alignment: .trailing)
                }
            }
        }
        .hudPanel()
    }

    func chartPanel(_ title: String, values: [Double], color: Color, minSpan: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HUDLabel(text: title)
            FadeChart(values: FadeChart.downsample(values), color: color, minSpan: minSpan).frame(height: 90)
        }
        .hudPanel()
    }
}

enum RideExport {
    static let stravaUpload = URL(string: "https://www.strava.com/upload/select")!

    /// Writes the FIT to a temporary file (for the iOS share sheet). FIT rather than TCX so Strava
    /// files it as a Virtual Ride.
    static func temporaryFIT(_ ride: RideRecord) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(FITExporter.fileName(for: ride))
        guard (try? FITExporter.fit(for: ride).write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }

    static func imageFileName(for ride: RideRecord) -> String {
        TCXExporter.fileName(for: ride).replacingOccurrences(of: ".tcx", with: ".png")
    }

    /// Writes the summary image to a temporary file (for the iOS share sheet).
    static func temporaryPNG(_ png: Data, for ride: RideRecord) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(imageFileName(for: ride))
        return (try? png.write(to: url, options: .atomic)) != nil ? url : nil
    }

    #if os(macOS)
    static func savePNG(_ png: Data, for ride: RideRecord) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = imageFileName(for: ride)
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? png.write(to: url, options: .atomic)
    }

    static func saveTCX(_ ride: RideRecord) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = TCXExporter.fileName(for: ride)
        panel.allowedContentTypes = [UTType(filenameExtension: "tcx") ?? .xml]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? TCXExporter.tcx(for: ride).write(to: url, atomically: true, encoding: .utf8)
    }

    /// Writes a FIT to Downloads, reveals it, and opens Strava's upload page. FIT rather than TCX
    /// so Strava files it as a Virtual Ride without any editing.
    static func sendToStrava(_ ride: RideRecord) -> String {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let url = dir.appendingPathComponent(FITExporter.fileName(for: ride))
        do {
            try FITExporter.fit(for: ride).write(to: url, options: .atomic)
        } catch {
            return "Could not write file: \(error.localizedDescription)"
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        NSWorkspace.shared.open(stravaUpload)
        return "Saved \(url.lastPathComponent) to Downloads — drag it onto the Strava upload page."
    }
    #endif
}
