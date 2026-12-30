import SwiftUI

final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published var ftp: Int { didSet { defaults.set(ftp, forKey: "ftp") } }
    @Published var riderWeight: Double { didSet { defaults.set(riderWeight, forKey: "riderWeight") } }
    @Published var themeID: String { didSet { defaults.set(themeID, forKey: "themeID") } }
    @Published var ergMode: Bool { didSet { defaults.set(ergMode, forKey: "ergMode") } }
    @Published var autoPause: Bool { didSet { defaults.set(autoPause, forKey: "autoPause") } }
    @Published var soundCues: Bool { didSet { defaults.set(soundCues, forKey: "soundCues") } }
    /// Seconds of averaging on the big power number. 0 = every trainer packet, instantly.
    @Published var powerSmoothing: Double { didSet { defaults.set(powerSmoothing, forKey: "powerSmoothing") } }

    @Published var zones: Zones {
        didSet {
            defaults.set(zones.powerBounds, forKey: "powerZones")
            defaults.set(zones.heartBounds, forKey: "heartZones")
            defaults.set(zones.thresholdHR, forKey: "thresholdHR")
        }
    }
    @Published var units: UnitSystem { didSet { defaults.set(units.rawValue, forKey: "units") } }

    /// Hex ANT+ network key (Mac ANT+ stick only), see `ANT.networkKey`.
    @Published var antNetworkKey: String { didSet { defaults.set(antNetworkKey, forKey: ANT.networkKeyDefaultsKey) } }

    /// "system", "light" or "dark".
    @Published var appearance: String { didSet { defaults.set(appearance, forKey: "appearance") } }

    /// nil follows macOS.
    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    func theme(for scheme: ColorScheme) -> Theme { Themes.named(themeID, dark: scheme == .dark) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ftp = defaults.object(forKey: "ftp") as? Int ?? 250
        riderWeight = defaults.object(forKey: "riderWeight") as? Double ?? 75
        appearance = defaults.string(forKey: "appearance") ?? "system"
        antNetworkKey = defaults.string(forKey: ANT.networkKeyDefaultsKey) ?? ""
        var zones = Zones()
        if let p = defaults.array(forKey: "powerZones") as? [Int], p.count == Zones.defaultPowerBounds.count { zones.powerBounds = p }
        // Older builds stored five % of max HR zones; a different count falls back to the defaults.
        if let h = defaults.array(forKey: "heartZones") as? [Int], h.count == Zones.defaultHeartBounds.count { zones.heartBounds = h }
        if let t = defaults.object(forKey: "thresholdHR") as? Int { zones.thresholdHR = t }
        self.zones = zones
        units = defaults.string(forKey: "units").flatMap(UnitSystem.init) ?? .metric
        let storedTheme = defaults.string(forKey: "themeID") ?? Themes.wout.id
        themeID = Themes.all.contains { $0.id == storedTheme } ? storedTheme : Themes.wout.id   // removed themes → Wout
        ergMode = defaults.object(forKey: "ergMode") as? Bool ?? true
        autoPause = defaults.object(forKey: "autoPause") as? Bool ?? true
        soundCues = defaults.object(forKey: "soundCues") as? Bool ?? true
        powerSmoothing = defaults.object(forKey: "powerSmoothing") as? Double ?? 0
    }
}
