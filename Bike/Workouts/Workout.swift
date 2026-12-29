import Foundation

struct WorkoutStep: Identifiable, Hashable, Codable {
    var id = UUID()
    var name: String
    var duration: Int     // seconds
    var low: Double       // fraction of FTP
    var high: Double      // fraction of FTP

    var mid: Double { (low + high) / 2 }

    func watts(ftp: Int, scale: Double = 1) -> ClosedRange<Int> {
        let lo = Int((Double(ftp) * low * scale).rounded())
        let hi = Int((Double(ftp) * high * scale).rounded())
        return lo...max(lo, hi)
    }

    func target(ftp: Int, scale: Double = 1) -> Int {
        Int((Double(ftp) * mid * scale).rounded())
    }
}

// Tolerant decoding: fields added later get defaults instead of failing the whole file.
extension WorkoutStep {
    private enum CodingKeys: String, CodingKey { case id, name, duration, low, high }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Step"
        duration = try c.decode(Int.self, forKey: .duration)
        low = try c.decode(Double.self, forKey: .low)
        high = try c.decodeIfPresent(Double.self, forKey: .high) ?? low
    }
}

extension Workout {
    private enum CodingKeys: String, CodingKey { case id, name, category, summary, steps, isCustom }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Custom workout"
        category = (try? c.decode(WorkoutCategory.self, forKey: .category)) ?? .custom
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        steps = try c.decode([WorkoutStep].self, forKey: .steps)
        isCustom = try c.decodeIfPresent(Bool.self, forKey: .isCustom) ?? true
    }
}

enum WorkoutCategory: String, CaseIterable, Codable, Identifiable {
    case easy = "Easy"
    case sweetSpot = "Sweet Spot"
    case threshold = "Threshold"
    case vo2max = "VO2max"
    case test = "Test"
    case custom = "Custom"

    var id: String { rawValue }
}

struct Workout: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var category: WorkoutCategory
    var summary: String
    var steps: [WorkoutStep]
    var isCustom = false

    var duration: Int { steps.reduce(0) { $0 + $1.duration } }

    /// Planned TSS at 100% intensity.
    var plannedTSS: Int {
        let t = steps.reduce(0.0) { $0 + Double($1.duration) * $1.mid * $1.mid }
        return Int((t / 3600 * 100).rounded())
    }

    struct Position {
        let index: Int
        let step: WorkoutStep
        let remaining: Int
        let stepStart: Int
    }

    func position(at t: Int) -> Position? {
        var start = 0
        for (i, step) in steps.enumerated() {
            if t < start + step.duration {
                return Position(index: i, step: step, remaining: start + step.duration - t, stepStart: start)
            }
            start += step.duration
        }
        return nil
    }

    func startOfStep(_ index: Int) -> Int {
        steps.prefix(index).reduce(0) { $0 + $1.duration }
    }
}
