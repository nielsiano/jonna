import Foundation

/// Training zones, editable in Settings. Power zones are % of FTP (Coggan's seven); heart-rate
/// zones are % of threshold heart rate (Friel's seven, as intervals.icu sets them by default).
struct Zones: Equatable {
    /// Upper bound of Z1–Z6 in % of FTP; Z7 is everything above.
    static let defaultPowerBounds = [55, 75, 90, 105, 120, 150]
    /// Lower bound of Z2–Z7 in % of threshold heart rate; Z1 is everything below.
    static let defaultHeartBounds = [80, 90, 94, 100, 102, 105]
    static let defaultThresholdHR = 165

    static let powerNames = ["Recovery", "Endurance", "Tempo", "Threshold", "VO2max", "Anaerobic", "Sprint"]
    static let heartNames = ["Recovery", "Aerobic", "Tempo", "Sub-threshold", "Super-threshold", "Aerobic capacity", "Anaerobic"]

    var powerBounds = defaultPowerBounds
    var heartBounds = defaultHeartBounds
    var thresholdHR = defaultThresholdHR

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

    /// Heart-rate zone 1–7, or nil without a reading.
    func heartZone(bpm: Int) -> Int? {
        guard thresholdHR > 0, bpm > 0 else { return nil }
        let pct = Double(bpm) / Double(thresholdHR) * 100
        return (heartBounds.lastIndex { pct >= Double($0) } ?? -1) + 2
    }

    /// % of threshold heart rate covered by a zone (1–7); nil upper bound for the top zone.
    func heartRange(_ zone: Int) -> (low: Int, high: Int?) {
        let i = zone - 1
        return (i == 0 ? 0 : heartBounds[i - 1], i < heartBounds.count ? heartBounds[i] : nil)
    }

    /// The lowest heart rate at or above `percent` of threshold, i.e. where a zone starts.
    func bpm(_ percent: Int) -> Int { (thresholdHR * percent + 99) / 100 }

    // MARK: Editing

    /// Moves one bound, keeping every zone at least 1% wide.
    mutating func setPowerBound(_ i: Int, to value: Int) {
        let lo = i == 0 ? 1 : powerBounds[i - 1] + 1
        let hi = i == powerBounds.count - 1 ? 300 : powerBounds[i + 1] - 1
        powerBounds[i] = min(hi, max(lo, value))
    }

    mutating func setHeartBound(_ i: Int, to value: Int) {
        let lo = i == 0 ? 50 : heartBounds[i - 1] + 1
        let hi = i == heartBounds.count - 1 ? 130 : heartBounds[i + 1] - 1
        heartBounds[i] = min(hi, max(lo, value))
    }
}
