import Foundation
#if os(macOS)
import IOKit
import IOUSBHost

/// Talks ANT+ to a Garmin/Dynastream USB stick (ANT USB2 or ANT USB-m) directly over USB,
/// opens an FE-C channel to the trainer and an optional heart-rate channel.
final class ANTStick {
    static let vendorID = 0x0FCF
    static let productIDs = [0x1008, 0x1009]   // ANT USB2-Stick, ANT USB-m

    static let fecChannel: UInt8 = 0
    static let hrChannel: UInt8 = 1

    var onSample: ((TrainerSample) -> Void)?
    var onTrainerFound: (() -> Void)?
    var onError: ((String) -> Void)?

    /// Shared by every instance, so a new stick's open() always waits for the old one's release.
    private static let usbQueue = DispatchQueue(label: "bike.ant.usb")
    private var queue: DispatchQueue { Self.usbQueue }
    private var device: IOUSBHostDevice?
    private var interface: IOUSBHostInterface?
    private var inPipe: IOUSBHostPipe?
    private var outPipe: IOUSBHostPipe?
    private var buffer: [UInt8] = []
    private var trainerFound = false
    private var running = false

    static var isPlugged: Bool {
        let service = findService(className: "IOUSBHostDevice")
        defer { if service != 0 { IOObjectRelease(service) } }
        return service != 0
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                try self.open()
                self.running = true
                self.readLoop()
                self.configureChannels()
            } catch {
                self.report("ANT+ stick: \(error.localizedDescription)")
            }
        }
    }

    /// Resets the stick (closing all channels) and releases the USB device.
    /// Captures self strongly: the owner usually drops its reference right after calling this.
    func stop() {
        onSample = nil
        onTrainerFound = nil
        onError = nil
        queue.async { [self] in
            guard running else { return }
            running = false
            write(ANT.message(0x4A, [0x00]))
            Thread.sleep(forTimeInterval: 0.2)   // let the reset go out before releasing the device
            interface?.destroy()                 // also aborts the pending read
            device?.destroy()
            interface = nil
            device = nil
            inPipe = nil
            outPipe = nil
        }
    }

    func send(_ message: [UInt8]) {
        queue.async { [weak self] in self?.write(message) }
    }

    // MARK: - USB

    private static func findService(className: String) -> io_service_t {
        for pid in productIDs {
            let match = IOServiceMatching(className) as NSMutableDictionary
            match["idVendor"] = vendorID
            match["idProduct"] = pid
            let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
            if service != 0 { return service }
        }
        return 0
    }

    private func open() throws {
        var ifService = Self.findService(className: "IOUSBHostInterface")
        if ifService == 0 {
            // Nothing has configured the stick yet — select configuration 1 ourselves.
            let devService = Self.findService(className: "IOUSBHostDevice")
            guard devService != 0 else { throw ANTError("No ANT+ USB stick found") }
            let dev = try IOUSBHostDevice(__ioService: devService, options: [], queue: queue, interestHandler: nil)
            IOObjectRelease(devService)
            try dev.__configure(withValue: 1, matchInterfaces: true)
            device = dev
            for _ in 0..<20 where ifService == 0 {
                Thread.sleep(forTimeInterval: 0.1)
                ifService = Self.findService(className: "IOUSBHostInterface")
            }
        }
        guard ifService != 0 else { throw ANTError("ANT+ stick has no usable interface") }
        defer { IOObjectRelease(ifService) }

        let iface = try IOUSBHostInterface(__ioService: ifService, options: [], queue: queue, interestHandler: nil)
        interface = iface
        inPipe = try iface.copyPipe(withAddress: 0x81)
        outPipe = try iface.copyPipe(withAddress: 0x01)
    }

    private func write(_ message: [UInt8]) {
        guard let outPipe else { return }
        let data = NSMutableData(bytes: message, length: message.count)
        try? outPipe.enqueueIORequest(with: data, completionTimeout: 1, completionHandler: { _, _ in _ = data })
    }

    private func readLoop() {
        guard running, let inPipe else { return }
        let data = NSMutableData(length: 64)!
        do {
            try inPipe.enqueueIORequest(with: data, completionTimeout: 0) { [weak self] status, count in
                guard let self else { return }
                if status == kIOReturnSuccess, count > 0 {
                    self.buffer += [UInt8](Data(bytes: data.bytes, count: count))
                    for frame in ANT.frames(from: &self.buffer) { self.handle(frame) }
                    self.readLoop()
                } else if status != kIOReturnAborted, self.running {
                    self.queue.asyncAfter(deadline: .now() + 0.2) { self.readLoop() }
                }
            }
        } catch {
            report("ANT+ read failed: \(error.localizedDescription)")
        }
    }

    // MARK: - ANT protocol

    private func configureChannels() {
        let steps: [[UInt8]] = [
            ANT.message(0x4A, [0x00]),                                  // reset
            ANT.message(0x46, [0x00] + (ANT.networkKey ?? [])),         // network key, from Settings
            // FE-C trainer: slave channel, device type 17, 8192 period (4 Hz), 2457 MHz
            ANT.message(0x42, [Self.fecChannel, 0x00, 0x00]),
            ANT.message(0x51, [Self.fecChannel, 0x00, 0x00, 0x11, 0x00]),
            ANT.message(0x44, [Self.fecChannel, 0xFF]),                 // search timeout: infinite
            ANT.message(0x43, [Self.fecChannel, 0x00, 0x20]),
            ANT.message(0x45, [Self.fecChannel, 57]),
            ANT.message(0x4B, [Self.fecChannel]),
            // Heart rate strap: device type 120, 8070 period
            ANT.message(0x42, [Self.hrChannel, 0x00, 0x00]),
            ANT.message(0x51, [Self.hrChannel, 0x00, 0x00, 0x78, 0x00]),
            ANT.message(0x44, [Self.hrChannel, 0xFF]),
            ANT.message(0x43, [Self.hrChannel, 0x86, 0x1F]),
            ANT.message(0x45, [Self.hrChannel, 57]),
            ANT.message(0x4B, [Self.hrChannel]),
        ]
        for (i, step) in steps.enumerated() {
            // The stick needs ~500 ms after reset, then a short gap between commands.
            let delay = i == 0 ? 0 : 0.6 + Double(i) * 0.05
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.write(step) }
        }
    }

    private func handle(_ frame: [UInt8]) {
        guard running else { return }
        guard frame.count >= 5, frame[2] == 0x4E || frame[2] == 0x4F else { return }
        let channel = frame[3]
        var sample: TrainerSample
        if channel == Self.fecChannel {
            sample = FEC.parse(frame)
            if !trainerFound {
                trainerFound = true
                DispatchQueue.main.async { self.onTrainerFound?() }
            }
        } else if channel == Self.hrChannel, frame.count >= 12 {
            sample = TrainerSample()
            let bpm = Int(frame[11])
            sample.heartRate = bpm > 0 ? bpm : nil
        } else {
            return
        }
        DispatchQueue.main.async { self.onSample?(sample) }
    }

    private func report(_ message: String) {
        DispatchQueue.main.async { self.onError?(message) }
    }
}

#else

/// iPhone and iPad have no USB ANT+ support; trainers connect over Bluetooth there.
final class ANTStick {
    static let fecChannel: UInt8 = 0
    static var isPlugged: Bool { false }
    var onSample: ((TrainerSample) -> Void)?
    var onTrainerFound: (() -> Void)?
    var onError: ((String) -> Void)?
    func start() { onError?("ANT+ needs a USB stick on a Mac — use Bluetooth") }
    func stop() {}
    func send(_ message: [UInt8]) {}
}
#endif

struct ANTError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
