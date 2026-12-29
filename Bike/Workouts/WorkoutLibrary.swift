import Foundation

/// Built-in sessions. Intensities are fractions of FTP.
enum WorkoutLibrary {
    static let builtIn: [Workout] = [
        easy(minutes: 45),
        easy(minutes: 60),
        easy(minutes: 90),
        Workout(
            id: "ss-3x15", name: "Sweet Spot 3×15", category: .sweetSpot,
            summary: "3 × 15 min at 88–93% with 5 min easy",
            steps: warmup + intervals(3, on: 15 * 60, 0.88, 0.93, off: 5 * 60) + cooldown
        ),
        Workout(
            id: "thr-2x20", name: "Threshold 2×20", category: .threshold,
            summary: "2 × 20 min at 95–100% with 5 min easy",
            steps: warmup + intervals(2, on: 20 * 60, 0.95, 1.00, off: 5 * 60) + cooldown
        ),
        Workout(
            id: "thr-3x12", name: "Threshold 3×12", category: .threshold,
            summary: "3 × 12 min at 96–102% with 4 min easy",
            steps: warmup + intervals(3, on: 12 * 60, 0.96, 1.02, off: 4 * 60) + cooldown
        ),
        Workout(
            id: "thr-overunder", name: "Over-Unders 3×9", category: .threshold,
            summary: "3 × 9 min alternating 2 min at 95% / 1 min at 105%",
            steps: warmup + overUnders(sets: 3) + cooldown
        ),
        Workout(
            id: "vo2-5x3", name: "VO2max 5×3", category: .vo2max,
            summary: "5 × 3 min at 110–120% with 3 min easy",
            steps: warmup + intervals(5, on: 3 * 60, 1.10, 1.20, off: 3 * 60) + cooldown
        ),
        Workout(
            id: "vo2-4x4", name: "VO2max 4×4", category: .vo2max,
            summary: "4 × 4 min at 106–115% with 4 min easy",
            steps: warmup + intervals(4, on: 4 * 60, 1.06, 1.15, off: 4 * 60) + cooldown
        ),
        Workout(
            id: "vo2-3030", name: "30/30s 3×8", category: .vo2max,
            summary: "3 sets of 8 × 30 s at 120–130% / 30 s easy, 5 min between sets",
            steps: warmup + thirtyThirties(sets: 3, reps: 8) + cooldown
        ),
        rampTest,
    ]

    /// Classic ramp test: +8% FTP each minute until you can't hold it. FTP ≈ 75% of best 1-min power.
    static let rampTest = Workout(
        id: "ramp-test", name: "Ramp Test", category: .test,
        summary: "Ride until failure, then End — FTP is estimated as 75% of your best minute",
        steps: [WorkoutStep(name: "Warm up", duration: 300, low: 0.40, high: 0.50)]
            + (0..<25).map { i in
                let p = 0.40 + 0.08 * Double(i)
                return WorkoutStep(name: "Ramp \(Int((p * 100).rounded()))%", duration: 60, low: p - 0.02, high: p + 0.02)
            }
    )

    static func easy(minutes: Int) -> Workout {
        Workout(
            id: "easy-\(minutes)", name: "Easy Ride \(minutes)", category: .easy,
            summary: "\(minutes) min steady endurance at 56–75%",
            steps: [
                WorkoutStep(name: "Warm up", duration: 300, low: 0.45, high: 0.55),
                WorkoutStep(name: "Endurance", duration: (minutes - 10) * 60, low: 0.56, high: 0.75),
                WorkoutStep(name: "Cool down", duration: 300, low: 0.40, high: 0.55),
            ]
        )
    }

    /// 13 min progressive warm-up with a short opener so the first interval doesn't come as a shock.
    static var warmup: [WorkoutStep] {
        [
            WorkoutStep(name: "Warm up", duration: 240, low: 0.45, high: 0.55),
            WorkoutStep(name: "Warm up", duration: 180, low: 0.55, high: 0.65),
            WorkoutStep(name: "Warm up", duration: 180, low: 0.65, high: 0.75),
            WorkoutStep(name: "Opener", duration: 60, low: 0.95, high: 1.05),
            WorkoutStep(name: "Easy before start", duration: 120, low: 0.50, high: 0.60),
        ]
    }

    static var cooldown: [WorkoutStep] {
        [
            WorkoutStep(name: "Cool down", duration: 300, low: 0.50, high: 0.60),
            WorkoutStep(name: "Cool down", duration: 300, low: 0.40, high: 0.50),
        ]
    }

    /// `reps` work intervals separated by recoveries (none after the last).
    static func intervals(_ reps: Int, on: Int, _ low: Double, _ high: Double,
                          off: Int, offLow: Double = 0.45, offHigh: Double = 0.55) -> [WorkoutStep] {
        (1...reps).flatMap { i -> [WorkoutStep] in
            var s = [WorkoutStep(name: "Interval \(i)/\(reps)", duration: on, low: low, high: high)]
            if i < reps { s.append(WorkoutStep(name: "Recover", duration: off, low: offLow, high: offHigh)) }
            return s
        }
    }

    static func overUnders(sets: Int) -> [WorkoutStep] {
        (1...sets).flatMap { set -> [WorkoutStep] in
            var s: [WorkoutStep] = []
            for _ in 0..<3 {
                s.append(WorkoutStep(name: "Under \(set)/\(sets)", duration: 120, low: 0.92, high: 0.97))
                s.append(WorkoutStep(name: "Over \(set)/\(sets)", duration: 60, low: 1.03, high: 1.08))
            }
            if set < sets { s.append(WorkoutStep(name: "Recover", duration: 300, low: 0.45, high: 0.55)) }
            return s
        }
    }

    static func thirtyThirties(sets: Int, reps: Int) -> [WorkoutStep] {
        (1...sets).flatMap { set -> [WorkoutStep] in
            var s: [WorkoutStep] = []
            for r in 1...reps {
                s.append(WorkoutStep(name: "On \(r)/\(reps) · set \(set)", duration: 30, low: 1.20, high: 1.30))
                s.append(WorkoutStep(name: "Off", duration: 30, low: 0.45, high: 0.55))
            }
            if set < sets { s.append(WorkoutStep(name: "Recover", duration: 300, low: 0.45, high: 0.55)) }
            return s
        }
    }
}
