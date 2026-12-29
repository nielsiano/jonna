import Foundation

enum PowerMath {
    /// Steady-state road speed for a given power and grade — used when the trainer doesn't report speed.
    static func speedKmh(watts: Int, massKg: Double, grade: Double = 0) -> Double {
        let rho = 1.225, cda = 0.32, crr = 0.004, g = 9.81
        let resist = (crr + grade / 100) * massKg * g
        guard watts > 0 || resist < 0 else { return 0 }
        let p = Double(watts)
        var v = 10.0
        for _ in 0..<30 {
            let f = 0.5 * rho * cda * v * v * v + resist * v - p
            let df = 1.5 * rho * cda * v * v + resist
            guard df > 0 else { v *= 1.5; continue }
            v = max(0.1, v - f / df)
        }
        return min(v * 3.6, 90)
    }

    /// Calories burned for a given amount of work: 1 kcal = 4.184 kJ at ~24% gross efficiency,
    /// which is why kcal ≈ kJ for cycling.
    static func kcal(fromKJ kJ: Double) -> Double { kJ / (4.184 * 0.24) }

    /// Normalized Power: 30 s rolling average, raised to the 4th, averaged, 4th root.
    static func normalizedPower(_ watts: [Int]) -> Int? {
        guard watts.count >= 30 else { return nil }
        var window = watts.prefix(30).reduce(0, +)
        var sum4 = pow(Double(window) / 30, 4)
        for i in 30..<watts.count {
            window += watts[i] - watts[i - 30]
            sum4 += pow(Double(window) / 30, 4)
        }
        return Int(pow(sum4 / Double(watts.count - 29), 0.25).rounded())
    }

    /// Best average power over `seconds`, or nil if the ride is shorter.
    static func best(_ watts: [Int], seconds: Int) -> Int? {
        guard watts.count >= seconds, seconds > 0 else { return nil }
        var window = watts.prefix(seconds).reduce(0, +)
        var best = window
        for i in seconds..<watts.count {
            window += watts[i] - watts[i - seconds]
            best = max(best, window)
        }
        return best / seconds
    }

    static func tss(seconds: Int, np: Int?, ftp: Int) -> Int {
        guard let np, ftp > 0 else { return 0 }
        let intensity = Double(np) / Double(ftp)
        return Int((Double(seconds) * Double(np) * intensity / (Double(ftp) * 3600) * 100).rounded())
    }

    /// Coggan power zone 1–7.
    static func zone(watts: Int, ftp: Int) -> Int {
        guard ftp > 0 else { return 1 }
        let pct = Double(watts) / Double(ftp)
        switch pct {
        case ..<0.56: return 1
        case ..<0.76: return 2
        case ..<0.91: return 3
        case ..<1.06: return 4
        case ..<1.21: return 5
        case ..<1.51: return 6
        default: return 7
        }
    }

    static let zoneNames = ["", "Recovery", "Endurance", "Tempo", "Threshold", "VO2max", "Anaerobic", "Sprint"]
}

enum Fmt {
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    static func km(_ km: Double) -> String {
        String(format: km < 100 ? "%.2f" : "%.1f", km)
    }

    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m) min"
    }
}
