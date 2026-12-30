import Foundation

/// Garmin FIT export. Unlike TCX, FIT can say the ride was virtual (sport cycling, sub-sport
/// virtual activity), so Strava files it as a Virtual Ride and keeps it out of outdoor totals.
enum FITExporter {
    static func fit(for ride: RideRecord) -> Data {
        var w = FITWriter()
        let start = fitTime(ride.start)
        let first = ride.samples.first?.t ?? 0
        let last = ride.samples.last?.t ?? 0
        let end = start + last

        w.define(0, global: 0, [(0, .enumeration), (1, .uint16), (2, .uint16), (4, .uint32), (8, .string(16))])
        w.write(0, [4, 255, 0, .number(start), "Jonna"])   // activity file; manufacturer: development

        // Timer events: start, stop/start around each pause (gaps in `t`), and the final stop.
        w.define(1, global: 21, [(253, .uint32), (0, .enumeration), (1, .enumeration)])
        w.write(1, [start + first, 0, 0])

        w.define(2, global: 20, [(253, .uint32), (5, .uint32), (6, .uint16), (2, .uint16),
                                 (3, .uint8), (4, .uint8), (7, .uint16)])
        var prev: RideSample?
        for s in ride.samples {
            if let p = prev, s.t - p.t > 1 {
                w.write(1, [start + p.t, 0, 4])
                w.write(1, [start + s.t, 0, 0])
            }
            let speed: Double = s.distance - (prev?.distance ?? 0)   // one sample per riding second
            let altitude: Int? = s.altitude.map { Int((($0 + 500) * 5).rounded()) }
            let row: [Int?] = [start + s.t, Int((s.distance * 100).rounded()), Int((speed * 1000).rounded()),
                               altitude, s.heartRate, s.cadence, s.power]
            w.write(2, row)
            prev = s
        }
        w.write(1, [end, 0, 4])

        w.define(3, global: 19, [(253, .uint32), (254, .uint16), (2, .uint32), (7, .uint32), (8, .uint32),
                                 (9, .uint32), (11, .uint16), (15, .uint8), (16, .uint8), (17, .uint8),
                                 (19, .uint16), (20, .uint16), (0, .enumeration), (1, .enumeration),
                                 (25, .enumeration), (39, .enumeration)])
        var lapStartDistance = 0.0
        for (i, range) in ride.lapRanges.enumerated() {
            let samples = ride.samples[range]
            let watts = samples.map { $0.power }
            let hrs = samples.compactMap { $0.heartRate }
            let cadences = samples.compactMap { $0.cadence }.filter { $0 > 0 }
            let lapFirst = samples.first?.t ?? 0, lapLast = samples.last?.t ?? 0
            let endDistance = samples.last?.distance ?? lapStartDistance
            let distance = Int(((endDistance - lapStartDistance) * 100).rounded())
            let row: [Int?] = [start + lapLast, i, start + lapFirst, (lapLast - lapFirst + 1) * 1000,
                               samples.count * 1000, distance, kcal(watts),
                               average(hrs), hrs.max(), average(cadences), average(watts), watts.max(),
                               9, 1, 2, 58]   // lap event, stop, cycling, virtual activity
            w.write(3, row)
            lapStartDistance = endDistance
        }

        w.define(4, global: 18, [(253, .uint32), (2, .uint32), (7, .uint32), (8, .uint32), (9, .uint32),
                                 (11, .uint16), (14, .uint16), (15, .uint16), (16, .uint8), (17, .uint8),
                                 (18, .uint8), (20, .uint16), (21, .uint16), (22, .uint16), (34, .uint16),
                                 (35, .uint16), (36, .uint16), (45, .uint16), (25, .uint16), (26, .uint16),
                                 (0, .enumeration), (1, .enumeration), (5, .enumeration), (6, .enumeration)])
        let distance = Int((ride.distanceKm * 100_000).rounded())
        let avgSpeed = Int((ride.avgSpeedKmh / 3.6 * 1000).rounded())
        let maxSpeed = Int((ride.maxSpeedKmh / 3.6 * 1000).rounded())
        let intensityFactor: Int? = ride.intensityFactor.map { Int(($0 * 1000).rounded()) }
        let session: [Int?] = [end, start + first, (last - first + 1) * 1000, ride.movingTime * 1000,
                               distance, ride.kcal, avgSpeed, maxSpeed,
                               ride.avgHeartRate, ride.maxHeartRate, ride.avgCadence, ride.avgPower, ride.maxPower,
                               ride.elevationGain, ride.normalizedPower, ride.tss * 10, intensityFactor, ride.ftp,
                               0, ride.lapRanges.count, 8, 1, 2, 58]   // session event, stop, cycling, virtual activity
        w.write(4, session)

        let localOffset = TimeZone.current.secondsFromGMT(for: ride.start)
        w.define(5, global: 34, [(253, .uint32), (0, .uint32), (1, .uint16), (2, .enumeration),
                                 (3, .enumeration), (4, .enumeration), (5, .uint32)])
        w.write(5, [end, ride.movingTime * 1000, 1, 0, 26, 1, end + localOffset])   // manual, activity event, stop

        return w.file()
    }

    static func fileName(for ride: RideRecord) -> String {
        TCXExporter.fileName(for: ride).replacingOccurrences(of: ".tcx", with: ".fit")
    }

    /// FIT timestamps count seconds from 1989-12-31 00:00 UTC.
    private static func fitTime(_ date: Date) -> Int { Int(date.timeIntervalSince1970) - 631_065_600 }

    private static func kcal(_ watts: [Int]) -> Int {
        Int(PowerMath.kcal(fromKJ: Double(watts.reduce(0, +)) / 1000).rounded())
    }

    private static func average(_ v: [Int]) -> Int? { v.isEmpty ? nil : v.reduce(0, +) / v.count }
}

/// A field value: a number (nil writes the type's "invalid" marker) or a string.
private enum FITValue: ExpressibleByIntegerLiteral, ExpressibleByStringLiteral, ExpressibleByNilLiteral {
    case number(Int?), text(String)
    init(integerLiteral v: Int) { self = .number(v) }
    init(stringLiteral v: String) { self = .text(v) }
    init(nilLiteral: ()) { self = .number(nil) }
}

private extension Array where Element == FITValue {
    init(_ values: [Int?]) { self = values.map { .number($0) } }
}

private enum FITType {
    case enumeration, uint8, uint16, uint32, string(Int)

    var size: Int {
        switch self {
        case .enumeration, .uint8: 1
        case .uint16: 2
        case .uint32: 4
        case .string(let n): n
        }
    }

    var baseType: UInt8 {
        switch self {
        case .enumeration: 0x00
        case .uint8: 0x02
        case .uint16: 0x84
        case .uint32: 0x86
        case .string: 0x07
        }
    }
}

/// Writes FIT records: each local message type is defined once, then written as plain data rows.
private struct FITWriter {
    private var body = Data()
    private var fields: [UInt8: [FITType]] = [:]

    mutating func define(_ local: UInt8, global: UInt16, _ defs: [(UInt8, FITType)]) {
        body.append(0x40 | local)
        body.append(contentsOf: [0, 0])   // reserved; little-endian
        body.append(contentsOf: [UInt8(global & 0xFF), UInt8(global >> 8), UInt8(defs.count)])
        for (num, type) in defs { body.append(contentsOf: [num, UInt8(type.size), type.baseType]) }
        fields[local] = defs.map(\.1)
    }

    mutating func write(_ local: UInt8, _ values: [Int?]) { write(local, [FITValue](values)) }

    mutating func write(_ local: UInt8, _ values: [FITValue]) {
        guard let types = fields[local] else { preconditionFailure("FIT message \(local) not defined") }
        body.append(local)
        for (type, value) in zip(types, values) {
            switch value {
            case .text(let s):
                var bytes = Array(s.utf8.prefix(type.size - 1))
                bytes += Array(repeating: 0, count: type.size - bytes.count)
                body.append(contentsOf: bytes)
            case .number(let n):
                let invalid = (1 << (type.size * 8)) - 1   // all bits set
                let v = n.map { min(invalid - 1, max(0, $0)) } ?? invalid
                for i in 0..<type.size { body.append(UInt8((v >> (8 * i)) & 0xFF)) }
            }
        }
    }

    /// Header + records + file CRC.
    func file() -> Data {
        var header = Data([14, 0x20, 0x54, 0x08])   // header size, protocol 2.0, profile 21.32
        let size = UInt32(body.count)
        header.append(contentsOf: (0..<4).map { UInt8((size >> (8 * $0)) & 0xFF) })
        header.append(contentsOf: Array(".FIT".utf8))
        let headerCRC = Self.crc(header)
        header.append(contentsOf: [UInt8(headerCRC & 0xFF), UInt8(headerCRC >> 8)])
        var file = header + body
        let fileCRC = Self.crc(file)
        file.append(contentsOf: [UInt8(fileCRC & 0xFF), UInt8(fileCRC >> 8)])
        return file
    }

    private static let crcTable: [UInt16] = [0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
                                             0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400]

    private static func crc(_ data: Data) -> UInt16 {
        var crc: UInt16 = 0
        for byte in data {
            for nibble in [byte & 0xF, byte >> 4] {
                let tmp = crcTable[Int(crc & 0xF)]
                crc = (crc >> 4) & 0x0FFF
                crc = crc ^ tmp ^ crcTable[Int(nibble)]
            }
        }
        return crc
    }
}
