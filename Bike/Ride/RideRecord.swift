import Foundation

struct RideSample: Codable {
    var t: Int             // seconds since ride start (wall clock, so pauses leave gaps)
    var power: Int
    var cadence: Int?
    var heartRate: Int?
    var distance: Double   // metres, cumulative
    var altitude: Double?  // metres, from the virtual route
}

/// A finished ride as saved to disk.
struct RideRecord: Identifiable, Codable {
    var id = UUID()
    var start: Date
    var title: String
    var ftp: Int
    var riderWeight: Double
    var samples: [RideSample]
    var lapStarts: [Int]?          // sample indices where laps began
    var workoutID: String?

    /// Sample ranges for each lap (the whole ride when no laps were taken).
    var lapRanges: [Range<Int>] {
        let starts = (lapStarts ?? [0]).filter { $0 < samples.count }
        let bounds = (starts.isEmpty ? [0] : starts) + [samples.count]
        return zip(bounds, bounds.dropFirst()).map { $0..<$1 }.filter { !$0.isEmpty }
    }

    var movingTime: Int { samples.count }
    var distanceKm: Double { (samples.last?.distance ?? 0) / 1000 }
    var avgSpeedKmh: Double { movingTime > 0 ? distanceKm / Double(movingTime) * 3600 : 0 }
    var maxSpeedKmh: Double {
        zip(samples, samples.dropFirst()).map { ($1.distance - $0.distance) * 3.6 }.max() ?? 0
    }

    var elevationGain: Int {
        let alts = samples.compactMap(\.altitude)
        return Int(zip(alts, alts.dropFirst()).reduce(0) { $0 + max(0, $1.1 - $1.0) })
    }

    /// Distance in km covered within a sample range.
    func distanceKm(in range: Range<Int>) -> Double {
        guard !range.isEmpty else { return 0 }
        let start = range.lowerBound > 0 ? samples[range.lowerBound - 1].distance : 0
        return (samples[range.upperBound - 1].distance - start) / 1000
    }
    var watts: [Int] { samples.map(\.power) }
    var avgPower: Int { samples.isEmpty ? 0 : watts.reduce(0, +) / samples.count }
    var maxPower: Int { watts.max() ?? 0 }
    var normalizedPower: Int? { PowerMath.normalizedPower(watts) }
    var kJ: Int { watts.reduce(0, +) / 1000 }
    var kcal: Int { Int(PowerMath.kcal(fromKJ: Double(watts.reduce(0, +)) / 1000).rounded()) }
    var tss: Int { PowerMath.tss(seconds: movingTime, np: normalizedPower, ftp: ftp) }
    var intensityFactor: Double? { normalizedPower.map { Double($0) / Double(ftp) } }

    var avgHeartRate: Int? { average(samples.compactMap(\.heartRate)) }
    var maxHeartRate: Int? { samples.compactMap(\.heartRate).max() }
    var avgCadence: Int? { average(samples.compactMap(\.cadence).filter { $0 > 0 }) }

    var isRampTest: Bool { workoutID == WorkoutLibrary.rampTest.id }

    /// Ramp test: 75% of best minute (needs warm-up + 3 ramp steps). Other rides of 20+ min: 95% of best 20 min.
    var estimatedFTP: Int? {
        let estimate: Int?
        if isRampTest {
            guard samples.count >= 300 + 180 else { return nil }
            estimate = PowerMath.best(watts, seconds: 60).map { Int(Double($0) * 0.75) }
        } else {
            estimate = PowerMath.best(watts, seconds: 1200).map { Int(Double($0) * 0.95) }
        }
        return estimate.map { min(600, max(80, $0)) }
    }

    var bestEfforts: [(label: String, watts: Int)] {
        [("5 s", 5), ("1 min", 60), ("5 min", 300), ("20 min", 1200)].compactMap { label, secs in
            PowerMath.best(watts, seconds: secs).map { (label, $0) }
        }
    }

    private func average(_ v: [Int]) -> Int? {
        v.isEmpty ? nil : v.reduce(0, +) / v.count
    }
}

/// Garmin TCX export — Strava imports power, cadence, heart rate and distance from it.
enum TCXExporter {
    static func tcx(for ride: RideRecord) -> String {
        let iso = ISO8601DateFormatter()
        let startString = iso.string(from: ride.start)
        var laps = ""
        var lapStartDistance = 0.0
        for range in ride.lapRanges {
            let samples = ride.samples[range]
            let watts = samples.map(\.power)
            let hrs = samples.compactMap(\.heartRate)
            let lapStart = ride.start.addingTimeInterval(TimeInterval(samples.first?.t ?? 0))
            let endDistance = samples.last?.distance ?? lapStartDistance
            laps += "<Lap StartTime=\"\(iso.string(from: lapStart))\">"
            laps += "<TotalTimeSeconds>\(samples.count)</TotalTimeSeconds>"
            laps += String(format: "<DistanceMeters>%.1f</DistanceMeters>", endDistance - lapStartDistance)
            laps += "<Calories>\(Int(PowerMath.kcal(fromKJ: Double(watts.reduce(0, +)) / 1000).rounded()))</Calories>"
            if !hrs.isEmpty {
                laps += "<AverageHeartRateBpm><Value>\(hrs.reduce(0, +) / hrs.count)</Value></AverageHeartRateBpm>"
                laps += "<MaximumHeartRateBpm><Value>\(hrs.max()!)</Value></MaximumHeartRateBpm>"
            }
            laps += "<Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod><Track>\n"
            for s in samples {
                let time = iso.string(from: ride.start.addingTimeInterval(TimeInterval(s.t)))
                laps += "<Trackpoint><Time>\(time)</Time>"
                if let alt = s.altitude { laps += String(format: "<AltitudeMeters>%.1f</AltitudeMeters>", alt) }
                laps += String(format: "<DistanceMeters>%.1f</DistanceMeters>", s.distance)
                if let hr = s.heartRate { laps += "<HeartRateBpm><Value>\(hr)</Value></HeartRateBpm>" }
                if let c = s.cadence { laps += "<Cadence>\(c)</Cadence>" }
                laps += "<Extensions><ns3:TPX><ns3:Watts>\(s.power)</ns3:Watts></ns3:TPX></Extensions></Trackpoint>\n"
            }
            laps += "</Track><Extensions><ns3:LX><ns3:AvgWatts>\(watts.reduce(0, +) / max(1, watts.count))</ns3:AvgWatts>"
            laps += "<ns3:MaxWatts>\(watts.max() ?? 0)</ns3:MaxWatts></ns3:LX></Extensions></Lap>\n"
            lapStartDistance = endDistance
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2" \
        xmlns:ns3="http://www.garmin.com/xmlschemas/ActivityExtension/v2" \
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        <Activities><Activity Sport="Biking"><Id>\(startString)</Id>
        \(laps)<Notes>\(escape(ride.title)) — indoor ride recorded with Jonna</Notes>
        <Creator xsi:type="Device_t"><Name>Jonna</Name><UnitId>0</UnitId><ProductID>0</ProductID>\
        <Version><VersionMajor>1</VersionMajor><VersionMinor>0</VersionMinor></Version></Creator>
        </Activity></Activities>
        </TrainingCenterDatabase>
        """
    }

    static func fileName(for ride: RideRecord) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmm"
        let slug = ride.title.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        return "\(f.string(from: ride.start))-\(slug).tcx"
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
