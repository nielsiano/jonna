import Foundation

enum ZoneStatus {
    case none, low, inZone, high
}

struct RideGoal: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case none = "None"
        case time = "Time"
        case distance = "Distance"
        case energy = "Energy"

        var id: String { rawValue }

        func unit(_ units: UnitSystem) -> String {
            switch self {
            case .none: ""
            case .time: "min"
            case .distance: units.distanceUnit
            case .energy: "kcal"
            }
        }

        var range: ClosedRange<Double> {
            switch self {
            case .none: 0...0
            case .time: 10...300
            case .distance: 5...200
            case .energy: 100...4000
            }
        }

        var step: Double {
            switch self {
            case .none: 0
            case .time: 5
            case .distance: 5
            case .energy: 50
            }
        }

        var defaultValue: Double {
            switch self {
            case .none: 0
            case .time: 60
            case .distance: 30
            case .energy: 800
            }
        }
    }

    var kind: Kind
    var value: Double
}

/// Live state for one ride. Ticks once per second and accumulates all metrics.
final class RideSession: ObservableObject {
    enum State { case ready, running, paused, autoPaused, finished }

    let workout: Workout?
    let route: Route
    let goal: RideGoal
    // From Settings; `apply(_:)` updates them when Settings change mid-ride.
    @Published private(set) var ftp: Int
    @Published private(set) var riderWeight: Double
    @Published private(set) var units: UnitSystem
    @Published private(set) var zones: Zones
    @Published private(set) var ergMode: Bool
    @Published private(set) var autoPause: Bool
    @Published private(set) var soundCues: Bool

    @Published private(set) var state: State = .ready
    @Published private(set) var elapsed = 0            // moving seconds
    @Published private(set) var workoutTime = 0        // position in the workout (skips jump ahead)
    @Published private(set) var avgPower = 0
    @Published private(set) var normalizedPower: Int?
    @Published private(set) var maxPower = 0
    @Published private(set) var distanceKm = 0.0
    @Published private(set) var kJ = 0.0
    var kcal: Double { PowerMath.kcal(fromKJ: kJ) }
    @Published private(set) var cadence: Int?
    @Published private(set) var heartRate: Int?
    @Published private(set) var avgCadence: Int?      // pedalling seconds only
    @Published private(set) var avgHeartRate: Int?
    @Published private(set) var speedKmh = 0.0
    @Published private(set) var grade = 0.0
    @Published private(set) var altitude = 0.0
    @Published private(set) var elevationGain = 0.0
    @Published var intensity = 1.0                     // workout target scale, ±5% steps
    @Published private(set) var lapStarts = [0]        // indices into `watts` where each lap began
    private(set) var lastLapManual = false             // false when the latest lap came from a workout step
    private var lapStep: Int? = 0                      // workout step the current lap belongs to

    private(set) var samples: [RideSample] = []
    private let recordID = UUID()   // same id for checkpoints and the final save, so they replace each other
    private(set) var watts: [Int] = []
    private let trainer: TrainerManager
    private var startDate: Date?
    private var timer: Timer?
    private var rolling30: [Int] = []
    private var sum4 = 0.0
    private var count4 = 0
    private var zeroStreak = 0
    private var cadenceSum = 0, cadenceCount = 0
    private var heartRateSum = 0, heartRateCount = 0

    init(workout: Workout?, route: Route, goal: RideGoal, settings: AppSettings, trainer: TrainerManager) {
        self.workout = workout
        self.route = route
        self.goal = workout == nil ? goal : RideGoal(kind: .none, value: 0)
        self.ftp = settings.ftp
        self.riderWeight = settings.riderWeight
        self.units = settings.units
        self.zones = settings.zones
        self.ergMode = settings.ergMode
        self.autoPause = settings.autoPause
        self.soundCues = settings.soundCues
        self.trainer = trainer

        // Tick from the start so the HUD shows live watts before START is pressed.
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit { timer?.invalidate() }

    // MARK: - Controls

    func start() {
        guard state == .ready else { return }
        startDate = Date()
        state = .running
        if workout == nil || !ergMode { trainer.resetResistance() }   // release any ERG left from earlier
        updateERG()
        updateGrade()
    }

    /// Settings changed mid-ride: switching ERG off releases the trainer to the road, and a new
    /// FTP or ERG switched on sets the target again.
    func apply(_ settings: AppSettings) {
        let ergReleased = ergMode && !settings.ergMode
        ftp = settings.ftp
        riderWeight = settings.riderWeight
        units = settings.units
        zones = settings.zones
        ergMode = settings.ergMode
        autoPause = settings.autoPause
        soundCues = settings.soundCues
        guard state != .ready, state != .finished else { return }
        if ergReleased, workout != nil {
            trainer.resetResistance()
            updateGrade()
        }
        updateERG()
    }

    func togglePause() {
        switch state {
        case .running, .autoPaused: state = .paused
        case .paused: state = .running
        default: break
        }
    }

    func skipStep() {
        guard let workout, let pos = workout.position(at: workoutTime) else { return }
        workoutTime = pos.stepStart + pos.step.duration
        updateERG()
    }

    func nudgeIntensity(_ delta: Double) {
        intensity = min(1.5, max(0.5, ((intensity + delta) * 100).rounded() / 100))
        updateERG()
    }

    /// Closes the current lap and starts a new one.
    func lap() {
        guard state != .ready, state != .finished, let last = lapStarts.last, watts.count > last else { return }
        lastLapManual = true
        lapStarts.append(watts.count)
        if soundCues { Cue.lap.play() }
    }

    /// Stops the ride and returns the record to save (nil if nothing was ridden).
    func finish() -> RideRecord? {
        guard state != .finished else { return nil }   // window close, quit and End can all land here
        timer?.invalidate()
        timer = nil
        state = .finished
        trainer.setTargetPower(nil)
        trainer.setGrade(0)
        return record()
    }

    /// The ride so far, without ending it — saved when the app goes to the background (iOS can
    /// kill a suspended app without warning). Nil until a minute has been ridden.
    func checkpoint() -> RideRecord? { state == .finished ? nil : record() }

    private func record() -> RideRecord? {
        guard let startDate, samples.count >= 60 else { return nil }   // under a minute isn't worth keeping
        return RideRecord(id: recordID, start: startDate, title: title, ftp: ftp, riderWeight: riderWeight,
                          samples: samples, lapStarts: lapStarts, workoutID: workout?.id)
    }

    // MARK: - Derived values

    var title: String {
        if let workout { return workout.name }
        return route.isFlat ? "Free Ride" : "Free Ride · \(route.name)"
    }

    /// The road grade is simulated whenever ERG isn't holding a workout target.
    var simulatesRoad: Bool { !route.isFlat && !(workout != nil && ergMode) }

    var avgSpeedKmh: Double { elapsed > 0 ? distanceKm / Double(elapsed) * 3600 : 0 }

    var position: Workout.Position? { workout?.position(at: workoutTime) }

    var nextStep: WorkoutStep? {
        guard let workout, let pos = position, pos.index + 1 < workout.steps.count else { return nil }
        return workout.steps[pos.index + 1]
    }

    struct Countdown: Equatable {
        let title: String
        let seconds: Int
        let harder: Bool
    }

    /// Countdown into the next step when the effort changes noticeably:
    /// 10 s before a harder step (5 s if the current step is short), 5 s before easing off.
    var countdown: Countdown? {
        guard state == .running, let pos = position, let next = nextStep else { return nil }
        let delta = next.mid - pos.step.mid
        if delta > 0.08 {
            let window = pos.step.duration >= 60 ? 10 : 5
            return pos.remaining <= window ? Countdown(title: next.name, seconds: pos.remaining, harder: true) : nil
        }
        if delta < -0.08 {
            let window = min(5, pos.step.duration / 4)
            return pos.remaining <= window ? Countdown(title: "Recover", seconds: pos.remaining, harder: false) : nil
        }
        return nil
    }

    var targetRange: ClosedRange<Int>? { position?.step.watts(ftp: ftp, scale: intensity) }

    func zone(for watts: Int) -> ZoneStatus {
        guard let r = targetRange, state != .ready else { return .none }
        if watts < r.lowerBound { return .low }
        if watts > r.upperBound { return .high }
        return .inZone
    }

    var lapNumber: Int { lapStarts.count }
    var lapTime: Int { watts.count - (lapStarts.last ?? 0) }
    var lapAvgPower: Int { average(watts[(lapStarts.last ?? 0)...]) }
    var lapDistanceKm: Double { distanceKm - distanceBefore(lapStarts.last ?? 0) }
    var lapAvgSpeedKmh: Double { lapTime > 0 ? lapDistanceKm / Double(lapTime) * 3600 : 0 }

    struct LapSummary {
        let number: Int
        let time: Int
        let avgPower: Int
        let distanceKm: Double
        var avgSpeedKmh: Double { time > 0 ? distanceKm / Double(time) * 3600 : 0 }
    }

    var lastLap: LapSummary? {
        guard lapStarts.count > 1 else { return nil }
        let a = lapStarts[lapStarts.count - 2], b = lapStarts[lapStarts.count - 1]
        return LapSummary(number: lapStarts.count - 1, time: b - a, avgPower: average(watts[a..<b]),
                          distanceKm: distanceBefore(b) - distanceBefore(a))
    }

    private func distanceBefore(_ index: Int) -> Double {
        index > 0 && index <= samples.count ? samples[index - 1].distance / 1000 : 0
    }

    private func average(_ slice: ArraySlice<Int>) -> Int {
        slice.isEmpty ? 0 : slice.reduce(0, +) / slice.count
    }

    var tss: Int { PowerMath.tss(seconds: elapsed, np: normalizedPower, ftp: ftp) }
    var intensityFactor: Double? { normalizedPower.map { Double($0) / Double(ftp) } }
    var workoutComplete: Bool { workout != nil && position == nil }

    /// 0...1 progress towards the goal or through the workout, nil when there is no goal.
    var progress: Double? {
        let p: Double
        if let workout {
            p = Double(workoutTime) / Double(max(1, workout.duration))
        } else {
            switch goal.kind {
            case .none: return nil
            case .time: p = Double(elapsed) / (goal.value * 60)
            case .distance: p = distanceKm / goal.value
            case .energy: p = kcal / goal.value
            }
        }
        return min(1, max(0, p))
    }

    var progressTitle: String {
        if let workout { return "\(workout.name) · \(Fmt.clock(workout.duration))" }
        switch goal.kind {
        case .none: return ""
        case .time: return "Goal · \(Int(goal.value)) min"
        case .distance: return "Goal · \(Int(units.distance(goal.value).rounded())) \(units.distanceUnit)"
        case .energy: return "Goal · \(Int(goal.value)) kcal"
        }
    }

    /// Seconds until a distance goal is reached at the ride's average speed (steadier than
    /// recent speed, which swings wildly between climbs and descents). Needs a minute of riding.
    var distanceETA: Int? {
        guard workout == nil, goal.kind == .distance, elapsed >= 60 else { return nil }
        let speed = avgSpeedKmh
        guard speed > 1 else { return nil }
        let remaining = goal.value - distanceKm
        guard remaining > 0 else { return nil }
        return Int(remaining / speed * 3600)
    }

    var progressRemaining: String {
        if (progress ?? 0) >= 1 { return "Complete" }
        if let workout { return "\(Fmt.clock(workout.duration - workoutTime)) left" }
        switch goal.kind {
        case .none: return ""
        case .time: return "\(Fmt.clock(Int(goal.value * 60) - elapsed)) left"
        case .distance:
            let left = "\(units.distanceLabel(goal.value - distanceKm)) left"
            return distanceETA.map { "\(left) · ETA \(Fmt.clock($0))" } ?? left
        case .energy: return "\(Int(goal.value - kcal)) kcal left"
        }
    }

    // MARK: - Tick

    private func tick() {
        let p = trainer.live.drainSecond()   // mean of every packet this second
        cadence = trainer.liveCadence
        heartRate = trainer.liveHeartRate


        guard state == .running || state == .autoPaused else { return }

        if autoPause {
            // Coasting down a simulated descent still moves you — don't pause for that.
            let coasting = simulatesRoad && PowerMath.speedKmh(watts: 0, massKg: riderWeight + 9, grade: grade) > 5
            zeroStreak = p == 0 && !coasting ? zeroStreak + 1 : 0
            if zeroStreak >= 3 {
                state = .autoPaused
                return
            }
            if state == .autoPaused { state = .running }
        }

        elapsed += 1
        if let workout {
            workoutTime += 1
            playCues()
            // Every workout step is its own lap, so exports split the ride the way it was planned.
            let step = workout.position(at: workoutTime - 1)?.index
            if step != lapStep, let last = lapStarts.last, watts.count > last {
                lastLapManual = false
                lapStarts.append(watts.count)
            }
            lapStep = step
        }

        watts.append(p)
        avgPower = watts.reduce(0, +) / watts.count
        maxPower = max(maxPower, p)
        kJ += Double(p) / 1000

        if let c = cadence, c > 0 {
            cadenceSum += c
            cadenceCount += 1
            avgCadence = cadenceSum / cadenceCount
        }
        if let hr = heartRate {
            heartRateSum += hr
            heartRateCount += 1
            avgHeartRate = heartRateSum / heartRateCount
        }

        rolling30.append(p)
        if rolling30.count > 30 { rolling30.removeFirst() }
        if rolling30.count == 30 {
            sum4 += pow(Double(rolling30.reduce(0, +)) / 30, 4)
            count4 += 1
            normalizedPower = Int(pow(sum4 / Double(count4), 0.25).rounded())
        }

        let roadGrade = simulatesRoad ? grade : 0
        speedKmh = trainer.liveSpeedKmh ?? PowerMath.speedKmh(watts: p, massKg: riderWeight + 9, grade: roadGrade)
        distanceKm += speedKmh / 3600

        let newAltitude = route.altitude(at: distanceKm * 1000)
        elevationGain += max(0, newAltitude - altitude)
        altitude = newAltitude

        samples.append(RideSample(
            // Wall clock (so pauses leave gaps), but never repeating or going backwards.
            t: max((samples.last?.t ?? -1) + 1, Int(Date().timeIntervalSince(startDate ?? Date()))),
            power: p,
            cadence: cadence,
            heartRate: heartRate,
            distance: distanceKm * 1000,
            altitude: route.isFlat ? nil : altitude
        ))

        updateERG()
        updateGrade()
    }

    #if DEBUG
    /// Runs the ride forward instantly — used by the snapshot renderer.
    func debugFastForward(seconds: Int) {
        for _ in 0..<seconds {
            trainer.debugDemoStep()
            tick()
        }
    }
    #endif

    /// Short beeps for the last 3 seconds of a step, a chime when the next one starts.
    private func playCues() {
        guard soundCues, let pos = position else { return }
        if pos.remaining <= 3 {
            Cue.countdown.play()
        } else if pos.remaining == pos.step.duration, pos.index > 0 {
            Cue.stepStart.play()
        }
    }

    private func updateGrade() {
        grade = route.grade(at: distanceKm * 1000)
        if simulatesRoad { trainer.setGrade(grade) }
    }

    private func updateERG() {
        guard workout != nil, ergMode, state != .ready else { return }
        trainer.setTargetPower(position?.step.target(ftp: ftp, scale: intensity))
    }
}
