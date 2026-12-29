import Foundation

/// One reading from a trainer. Fields are nil when that packet didn't carry them.
struct TrainerSample {
    var power: Int?
    var cadence: Int?
    var speedKmh: Double?
    var heartRate: Int?
}

struct ByteReader {
    private let bytes: [UInt8]
    private var i = 0

    init(_ data: Data) { bytes = [UInt8](data) }

    mutating func u8() -> UInt8? {
        guard i < bytes.count else { return nil }
        defer { i += 1 }
        return bytes[i]
    }

    mutating func u16() -> UInt16? {
        guard i + 1 < bytes.count else { return nil }
        defer { i += 2 }
        return UInt16(bytes[i]) | UInt16(bytes[i + 1]) << 8
    }

    mutating func s16() -> Int16? { u16().map { Int16(bitPattern: $0) } }

    mutating func u32() -> UInt32? {
        guard let lo = u16(), let hi = u16() else { return nil }
        return UInt32(lo) | UInt32(hi) << 16
    }

    mutating func skip(_ n: Int) { i += n }
}

/// Bluetooth Fitness Machine Service (FTMS) — used by Tacx Neo/Flux/Flow on current firmware.
enum FTMS {
    /// Indoor Bike Data characteristic (0x2AD2).
    static func parseIndoorBike(_ data: Data) -> TrainerSample {
        var r = ByteReader(data)
        var s = TrainerSample()
        guard let flags = r.u16() else { return s }
        func has(_ bit: Int) -> Bool { flags & (1 << bit) != 0 }

        if !has(0) { s.speedKmh = r.u16().map { Double($0) / 100 } }   // bit 0 = "more data" (inverted)
        if has(1) { r.skip(2) }                                          // average speed
        if has(2) { s.cadence = r.u16().map { Int($0) / 2 } }            // 0.5 rpm
        if has(3) { r.skip(2) }                                          // average cadence
        if has(4) { r.skip(3) }                                          // total distance
        if has(5) { r.skip(2) }                                          // resistance level
        if has(6) { s.power = r.s16().map { max(0, Int($0)) } }
        if has(7) { r.skip(2) }                                          // average power
        if has(8) { r.skip(5) }                                          // expended energy
        if has(9) { s.heartRate = r.u8().map(Int.init).flatMap { $0 > 0 ? $0 : nil } }
        return s
    }

    static let requestControl: [UInt8] = [0x00]
    static let start: [UInt8] = [0x07]

    static func targetPower(_ watts: Int) -> [UInt8] {
        let w = UInt16(bitPattern: Int16(clamping: watts))
        return [0x05, UInt8(w & 0xFF), UInt8(w >> 8)]
    }

    /// Road simulation at a grade (percent) — also releases ERG.
    static func simulation(grade: Double) -> [UInt8] {
        let g = UInt16(bitPattern: Int16(clamping: Int((grade * 100).rounded())))   // 0.01 % units
        return [0x11, 0x00, 0x00, UInt8(g & 0xFF), UInt8(g >> 8), 40, 51]           // crr 0.004, CdA 0.51
    }
}

/// Bluetooth Cycling Power Service — fallback for trainers/power meters without FTMS.
enum CyclingPower {
    struct State {
        var crankRevs: UInt16?
        var crankTime: UInt16?
        var wheelRevs: UInt32?
        var wheelTime: UInt16?
        var lastCrankMove = Date()
    }

    static func parse(_ data: Data, state: inout State) -> TrainerSample {
        var r = ByteReader(data)
        var s = TrainerSample()
        guard let flags = r.u16(), let power = r.s16() else { return s }
        func has(_ bit: Int) -> Bool { flags & (1 << bit) != 0 }
        s.power = max(0, Int(power))

        if has(0) { r.skip(1) }   // pedal power balance
        if has(2) { r.skip(2) }   // accumulated torque
        if has(4), let revs = r.u32(), let time = r.u16() {
            if let lastRevs = state.wheelRevs, let lastTime = state.wheelTime {
                let dt = Double(time &- lastTime) / 2048
                let dRevs = revs &- lastRevs
                if dt > 0, dRevs < 1000 { s.speedKmh = Double(dRevs) * 2.105 / dt * 3.6 }
            }
            state.wheelRevs = revs
            state.wheelTime = time
        }
        if has(5), let revs = r.u16(), let time = r.u16() {
            if let lastRevs = state.crankRevs, let lastTime = state.crankTime {
                let dt = Double(time &- lastTime) / 1024
                if dt > 0 {
                    s.cadence = Int((Double(revs &- lastRevs) / dt * 60).rounded())
                    state.lastCrankMove = Date()
                } else if Date().timeIntervalSince(state.lastCrankMove) > 2.5 {
                    s.cadence = 0
                }
            }
            state.crankRevs = revs
            state.crankTime = time
        }
        return s
    }
}

/// ANT+ messages. Used both by the USB ANT+ stick and by Tacx's "FE-C over Bluetooth",
/// which tunnels the exact same ANT message frames.
enum ANT {
    /// The ANT+ network key isn't distributed with Jonna (ANT+ licensing); riders add the key
    /// from thisisant.com in Settings. Stored as hex, separators ignored.
    static let networkKeyDefaultsKey = "antNetworkKey"

    static var networkKey: [UInt8]? { parseKey(UserDefaults.standard.string(forKey: networkKeyDefaultsKey) ?? "") }

    static func parseKey(_ text: String) -> [UInt8]? {
        let hex = text.replacingOccurrences(of: "0x", with: "", options: .caseInsensitive).filter(\.isHexDigit)
        guard hex.count == 16 else { return nil }
        return stride(from: 0, to: 16, by: 2).compactMap { i in
            UInt8(String(hex[hex.index(hex.startIndex, offsetBy: i)...].prefix(2)), radix: 16)
        }
    }

    static let sync: UInt8 = 0xA4

    static func message(_ id: UInt8, _ payload: [UInt8]) -> [UInt8] {
        var m: [UInt8] = [sync, UInt8(payload.count), id] + payload
        m.append(m.reduce(0, ^))
        return m
    }

    /// Splits a byte stream into complete ANT frames, keeping any partial frame in `buffer`.
    static func frames(from buffer: inout [UInt8]) -> [[UInt8]] {
        var out: [[UInt8]] = []
        while true {
            guard let start = buffer.firstIndex(of: sync) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 2 else { break }
            let total = Int(buffer[1]) + 4
            guard buffer.count >= total else { break }
            let frame = Array(buffer[0..<total])
            if frame.dropLast().reduce(0, ^) == frame.last {
                out.append(frame)
                buffer.removeFirst(total)
            } else {
                buffer.removeFirst()   // bad frame (e.g. corrupt length): resync from the next sync byte
            }
        }
        return out
    }
}

/// ANT+ FE-C (Fitness Equipment Control) data pages.
enum FEC {
    /// Parses an ANT broadcast/ack data frame: [A4, len, id, channel, page, 7 bytes..., checksum].
    static func parse(_ frame: [UInt8]) -> TrainerSample {
        var s = TrainerSample()
        guard frame.count >= 13, frame[0] == ANT.sync, frame[2] == 0x4E || frame[2] == 0x4F else { return s }
        let p = Array(frame[4..<12])
        switch p[0] {
        case 0x10: // General FE data
            s.speedKmh = Double(UInt16(p[4]) | UInt16(p[5]) << 8) * 0.001 * 3.6
            if p[6] != 0xFF, p[6] > 0 { s.heartRate = Int(p[6]) }
        case 0x19: // Specific trainer data
            if p[2] != 0xFF { s.cadence = Int(p[2]) }
            let watts = Int(UInt16(p[5]) | UInt16(p[6] & 0x0F) << 8)
            if watts != 0xFFF { s.power = watts }
        default:
            break
        }
        return s
    }

    static func parse(_ data: Data) -> TrainerSample { parse([UInt8](data)) }

    /// Page 49 — target power (ERG), 0.25 W units. Sent as acknowledged data.
    static func targetPower(_ watts: Int, channel: UInt8) -> [UInt8] {
        let v = UInt16(clamping: max(0, watts) * 4)
        return ANT.message(0x4F, [channel, 0x31, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, UInt8(v & 0xFF), UInt8(v >> 8)])
    }

    /// Page 51 — track resistance at a grade (percent), which also releases ERG.
    static func simulation(grade: Double, channel: UInt8) -> [UInt8] {
        let g = UInt16(clamping: Int(((grade + 200) * 100).rounded()))   // offset -200 %, 0.01 % units
        return ANT.message(0x4F, [channel, 0x33, 0xFF, 0xFF, 0xFF, 0xFF, UInt8(g & 0xFF), UInt8(g >> 8), 0xFF])
    }
}

enum HeartRate {
    static func parse(_ data: Data) -> Int? {
        var r = ByteReader(data)
        guard let flags = r.u8() else { return nil }
        let bpm = flags & 0x01 != 0 ? r.u16().map(Int.init) : r.u8().map(Int.init)
        return bpm.flatMap { $0 > 0 ? $0 : nil }
    }
}
