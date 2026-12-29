import SwiftUI

/// Display units. Everything is stored and computed in metric; this only converts for display
/// and for goal input.
enum UnitSystem: String, CaseIterable {
    case metric, imperial

    static let kmPerMile = 1.609344
    static let feetPerMetre = 3.28084
    static let poundsPerKg = 2.20462

    var distanceUnit: String { self == .metric ? "km" : "mi" }
    var speedUnit: String { self == .metric ? "km/h" : "mph" }
    var elevationUnit: String { self == .metric ? "m" : "ft" }
    var weightUnit: String { self == .metric ? "kg" : "lb" }

    /// Kilometres → display distance.
    func distance(_ km: Double) -> Double { self == .metric ? km : km / Self.kmPerMile }
    /// Display distance → kilometres.
    func kilometres(_ value: Double) -> Double { self == .metric ? value : value * Self.kmPerMile }
    func speed(_ kmh: Double) -> Double { distance(kmh) }
    func elevation(_ metres: Double) -> Double { self == .metric ? metres : metres * Self.feetPerMetre }
    func weight(_ kg: Double) -> Double { self == .metric ? kg : kg * Self.poundsPerKg }

    // Formatted, without units.
    func distanceText(_ km: Double) -> String { Fmt.km(distance(km)) }
    func speedText(_ kmh: Double) -> String { String(format: "%.1f", speed(kmh)) }

    // Formatted, with units.
    func distanceLabel(_ km: Double) -> String { "\(distanceText(km)) \(distanceUnit)" }
    func speedLabel(_ kmh: Double) -> String { "\(speedText(kmh)) \(speedUnit)" }
    func elevationLabel(_ metres: Double) -> String { "\(Int(elevation(metres).rounded())) \(elevationUnit)" }
}

private struct UnitsKey: EnvironmentKey {
    static let defaultValue = UnitSystem.metric
}

extension EnvironmentValues {
    var units: UnitSystem {
        get { self[UnitsKey.self] }
        set { self[UnitsKey.self] = newValue }
    }
}
