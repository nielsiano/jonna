import Foundation

/// Training zones, editable in Settings. Power zones are % of FTP (Coggan's seven); heart-rate
/// zones are % of max heart rate (the common five-zone split, as in Garmin's default).
struct Zones: Equatable {
    /// Upper bound of Z1–Z6 in % of FTP; Z7 is everything above.
    static let defaultPowerBounds = [55, 75, 90, 105, 120, 150]
    /// Lower bound of Z1–Z5 in % of max heart rate; Z5 runs to 100%.
    static let defaultHeartBounds = [50, 60, 70, 80, 90]
    static let defaultMaxHR = 185

    static let powerNames = ["Recovery", "Endurance", "Tempo", "Threshold", "VO2max", "Anaerobic", "Sprint"]
    static let heartNames = ["Recovery", "Endurance", "Tempo", "Threshold", "Maximum"]

    var powerBounds = defaultPowerBounds
    var heartBounds = defaultHeartBounds
    var maxHR = defaultMaxHR

    static let standard = Zones()

    // MARK: Power

    /// Power zone 1–7. A bound is inclusive: at 55% of FTP you're still in Z1.
    func powerZone(watts: Int, ftp: Int) -> Int {
        guard ftp > 0 else { return 1 }
        let pct = Double(watts) / Double(ftp) * 100
        return (powerBounds.firstIndex { pct < Double($0) + 1 } ?? powerBounds.count) + 1
    }

    /// % of FTP covered by a zone (1–7); nil upper bound for the top zone.
    func powerRange(_ zone: Int) -> (low: Int, high: Int?) {
        let i = zone - 1
        let low = i == 0 ? 0 : powerBounds[i - 1] + 1
        return (low, i < powerBounds.count ? powerBounds[i] : nil)
    }

    // MARK: Heart rate

    /// Heart-rate zone 1–5, or nil below Z1.
    func heartZone(bpm: Int) -> Int? {
        guard maxHR > 0 else { return nil }
        let pct = Double(bpm) / Double(maxHR) * 100
        guard let first = heartBounds.first, pct >= Double(first) else { return nil }
        return heartBounds.lastIndex { pct >= Double($0) }.map { $0 + 1 }
    }

    /// % of max heart rate covered by a zone (1–5).
    func heartRange(_ zone: Int) -> (low: Int, high: Int) {
        let i = zone - 1
        return (heartBounds[i], i + 1 < heartBounds.count ? heartBounds[i + 1] : 100)
    }

    func bpm(_ percent: Int) -> Int { Int((Double(maxHR) * Double(percent) / 100).rounded()) }

    // MARK: Editing

    /// Moves one bound, keeping every zone at least 1% wide.
    mutating func setPowerBound(_ i: Int, to value: Int) {
        let lo = i == 0 ? 1 : powerBounds[i - 1] + 1
        let hi = i == powerBounds.count - 1 ? 300 : powerBounds[i + 1] - 1
        powerBounds[i] = min(hi, max(lo, value))
    }

    mutating func setHeartBound(_ i: Int, to value: Int) {
        let lo = i == 0 ? 30 : heartBounds[i - 1] + 1
        let hi = i == heartBounds.count - 1 ? 99 : heartBounds[i + 1] - 1
        heartBounds[i] = min(hi, max(lo, value))
    }
}
