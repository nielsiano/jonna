import Foundation

/// A virtual road: a looped list of constant-grade segments. The trainer gets the grade
/// as simulation resistance during free rides.
struct Route: Identifiable, Hashable {
    struct Segment: Hashable {
        var length: Double   // metres
        var grade: Double    // percent
    }

    let id: String
    let name: String
    /// Character of the route, without distances (those depend on the unit system).
    let detail: String
    let segments: [Segment]

    var length: Double { segments.reduce(0) { $0 + $1.length } }
    var isFlat: Bool { segments.allSatisfy { $0.grade == 0 } }

    func summary(_ units: UnitSystem) -> String {
        isFlat ? detail : "\(Int(units.distance(length / 1000).rounded())) \(units.distanceUnit) loop · \(detail)"
    }

    /// Climbing per lap of the route, in metres.
    var climb: Double { segments.reduce(0) { $0 + max(0, $1.length * $1.grade / 100) } }

    func grade(at distance: Double) -> Double {
        segment(at: distance).segment.grade
    }

    /// Altitude above the route start, continuing across loops (each loop ends where it started).
    func altitude(at distance: Double) -> Double {
        let (_, offset, index) = segment(at: distance)
        let before = segments.prefix(index).reduce(0) { $0 + $1.length * $1.grade / 100 }
        return before + offset * segments[index].grade / 100
    }

    /// (distance, altitude) points for drawing one loop.
    var profile: [(Double, Double)] {
        var d = 0.0, alt = 0.0
        var points = [(0.0, 0.0)]
        for s in segments {
            d += s.length
            alt += s.length * s.grade / 100
            points.append((d, alt))
        }
        return points
    }

    private func segment(at distance: Double) -> (segment: Segment, offset: Double, index: Int) {
        var d = distance.truncatingRemainder(dividingBy: max(1, length))
        for (i, s) in segments.enumerated() {
            if d < s.length { return (s, d, i) }
            d -= s.length
        }
        return (segments[segments.count - 1], segments[segments.count - 1].length, segments.count - 1)
    }
}

enum Routes {
    static let flat = Route(
        id: "flat", name: "Flat", detail: "Endless flat road",
        segments: [.init(length: 10_000, grade: 0)]
    )

    /// ~18 km of gentle rollers. Rises and drops balance out so the loop closes.
    static let rolling = Route(
        id: "rolling", name: "Rolling", detail: "short 2–5% rollers",
        segments: [
            (1500, 0), (800, 2.5), (600, 4), (500, -3), (700, -2), (1200, 0.5),
            (900, 3), (400, 5), (700, -4), (800, -2.5), (1500, 0), (600, 3.5),
            (1000, 2), (500, -2), (900, -3), (1400, -0.5), (700, 4.5), (500, -2.5),
            (900, -2), (1000, -1.8), (1000, 0),
        ].map { Route.Segment(length: $0.0, grade: $0.1) }
    )

    /// ~32 km: a 9 km climb at 4–8%, a descent, and a flat run back.
    static let mountain = Route(
        id: "mountain", name: "Mountain", detail: "long climb at 4–8%",
        segments: [
            (3000, 0), (1500, 4), (2000, 6), (1500, 7.5), (2000, 6.5), (1000, 8), (1000, 4.8),
            (800, 0), (3000, -6), (3500, -6.5), (2600, -4), (2000, -2), (8100, 0),
        ].map { Route.Segment(length: $0.0, grade: $0.1) }
    )

    static let all = [flat, rolling, mountain]

    static func named(_ id: String) -> Route { all.first { $0.id == id } ?? flat }
}
