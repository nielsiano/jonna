import Foundation

/// The live power stream, kept separate from everything else so a new trainer packet
/// only redraws the views that show live power — not the whole HUD.
final class LiveMetrics: ObservableObject {
    /// Power as displayed: the newest packet, or a short rolling average if smoothing is on.
    @Published private(set) var power = 0

    var smoothing: TimeInterval = 0   // seconds; 0 = show every packet as-is

    private var window: [(time: TimeInterval, watts: Int)] = []
    private var secondSum = 0
    private var secondCount = 0
    private var lastRaw = 0
    private var lastPacket: TimeInterval = 0
    private var staleTimer: Timer?

    init() {
        // Drop to 0 if the trainer goes quiet (packets normally arrive every ~250 ms).
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, self.power != 0, self.isStale else { return }
            self.window.removeAll()
            self.power = 0
        }
        RunLoop.main.add(t, forMode: .common)
        staleTimer = t
    }

    deinit { staleTimer?.invalidate() }

    var isStale: Bool { now - lastPacket > 3 }

    func push(_ watts: Int) {
        let t = now
        lastRaw = watts
        lastPacket = t
        secondSum += watts
        secondCount += 1

        let shown: Int
        if smoothing > 0 {
            window.append((t, watts))
            window.removeAll { t - $0.time > smoothing }
            shown = window.reduce(0) { $0 + $1.watts } / window.count
        } else {
            shown = watts
        }
        if shown != power { power = shown }   // skip redundant publishes
    }

    /// Mean of every packet since the last call — what gets recorded for that second.
    func drainSecond() -> Int {
        defer { secondSum = 0; secondCount = 0 }
        if isStale { return 0 }
        return secondCount > 0 ? secondSum / secondCount : lastRaw
    }

    func reset() {
        window.removeAll()
        secondSum = 0
        secondCount = 0
        lastRaw = 0
        lastPacket = 0
        power = 0
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
