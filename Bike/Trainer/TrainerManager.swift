import CoreBluetooth
import Foundation

enum BLE {
    static let ftms = CBUUID(string: "1826")
    static let indoorBikeData = CBUUID(string: "2AD2")
    static let ftmsControlPoint = CBUUID(string: "2AD9")
    static let cyclingPower = CBUUID(string: "1818")
    static let cyclingPowerMeasurement = CBUUID(string: "2A63")
    static let heartRate = CBUUID(string: "180D")
    static let heartRateMeasurement = CBUUID(string: "2A37")
    // Tacx FE-C over Bluetooth (older Tacx firmware without FTMS)
    static let tacxFEC = CBUUID(string: "6E40FEC1-B5A3-F393-E0A9-E50E24DCCA9E")
    static let tacxFECRead = CBUUID(string: "6E40FEC2-B5A3-F393-E0A9-E50E24DCCA9E")
    static let tacxFECWrite = CBUUID(string: "6E40FEC3-B5A3-F393-E0A9-E50E24DCCA9E")
}

enum TrainerLink: String {
    case ant = "ANT+ FE-C"
    case ftms = "Bluetooth FTMS"
    case fec = "Bluetooth FE-C"
    case power = "Bluetooth Power"
    case demo = "Demo"
}

struct DiscoveredTrainer: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var protocols: String
}

/// Single source of live trainer data for the app, whatever the connection type.
final class TrainerManager: NSObject, ObservableObject {
    enum Status: Equatable {
        case disconnected
        case unavailable(String)
        case scanning
        case connecting(String)
        case connected(String)
    }

    @Published private(set) var status: Status = .disconnected
    @Published private(set) var discovered: [DiscoveredTrainer] = []
    /// Bluetooth heart-rate straps, connected alongside the trainer.
    @Published private(set) var discoveredHR: [DiscoveredTrainer] = []
    @Published private(set) var hrStatus: Status = .disconnected
    @Published private(set) var link: TrainerLink?
    /// Live power for the display. Deliberately not @Published here: packets arrive several
    /// times a second and should only redraw the views that observe `live`.
    let live = LiveMetrics()
    private(set) var power = 0
    private(set) var cadence: Int?
    private(set) var speedKmh: Double?
    private(set) var heartRate: Int?
    @Published private(set) var isScanning = false
    @Published private(set) var controlDenied = false   // FTMS refused control (e.g. another app holds it)
    @Published private(set) var targetPower: Int?
    @Published private(set) var grade = 0.0
    @Published private(set) var antStickPresent = ANTStick.isPlugged

    var isConnected: Bool {
        if case .connected = status { return true }
        return false
    }

    var canControl: Bool {
        switch link {
        case .ant, .demo: true
        case .ftms: ftmsControl != nil && !controlDenied
        case .fec: fecWrite != nil
        default: false
        }
    }

    /// Power, or 0 once the trainer has gone quiet for a few seconds.
    var livePower: Int { isFresh ? power : 0 }
    var liveCadence: Int? { isFresh ? cadence : nil }
    var liveSpeedKmh: Double? { isFresh ? speedKmh : nil }
    var liveHeartRate: Int? { Date().timeIntervalSince(lastHeartRate) < 5 ? heartRate : nil }
    private var isFresh: Bool { Date().timeIntervalSince(lastData) < 3 }

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var ftmsControl: CBCharacteristic?
    private var fecWrite: CBCharacteristic?
    private var cpsState = CyclingPower.State()
    private var powerFromCPS = false   // once the power-meter service streams, prefer it over FTMS for watts
    private var wantScan = false
    private var pendingReconnect: UUID?
    private var triedReconnect = false
    private let lastTrainerKey = "lastTrainer"   // "ant" or a Bluetooth peripheral UUID
    private var lastData = Date.distantPast
    private var lastHeartRate = Date.distantPast
    private var ftmsQueue: [[UInt8]] = []
    private var ftmsBusy = false
    private var ftmsTimeout: DispatchWorkItem?
    private var resendTimer: Timer?
    private var ant: ANTStick?
    private var demoTimer: Timer?
    private var stickPoll: Timer?
    private var hrPeripheral: CBPeripheral?
    private var pendingHRReconnect: UUID?
    private let lastHRKey = "lastHeartRateStrap"
    private var lastStrapHeartRate = Date.distantPast
    private var connectTimeout: DispatchWorkItem?
    private var scanWindow: DispatchWorkItem?
    private var demoPower = 150.0
    private var demoTick = 0.0

    // MARK: - Scanning & connecting

    func startScan() {
        wantScan = true
        discovered = []
        discoveredHR = []
        antStickPresent = ANTStick.isPlugged
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        } else {
            beginScanIfReady()
        }
        // Notice an ANT+ stick plugged in while the picker is open.
        stickPoll?.invalidate()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let present = ANTStick.isPlugged
            if present != self.antStickPresent { self.antStickPresent = present }
        }
        RunLoop.main.add(t, forMode: .common)
        stickPoll = t
    }

    func stopScan() {
        wantScan = false
        isScanning = false
        scanWindow?.cancel()
        stickPoll?.invalidate()
        stickPoll = nil
        central?.stopScan()
        if status == .scanning { status = .disconnected }
    }

    private func beginScanIfReady() {
        guard let central, central.state == .poweredOn, wantScan else { return }
        isScanning = true
        // Only show "scanning" when idle — never hide a live or pending connection.
        switch status {
        case .disconnected, .unavailable: status = .scanning
        default: break
        }
        central.scanForPeripherals(withServices: nil)
        // Search for a while, then stop; the picker offers "Search again".
        let window = DispatchWorkItem { [weak self] in
            guard let self, self.isScanning else { return }
            self.wantScan = false
            self.isScanning = false
            self.central?.stopScan()
            if self.status == .scanning { self.status = .disconnected }
        }
        scanWindow?.cancel()
        scanWindow = window
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: window)
    }

    /// Reconnects to the trainer used last time, once per launch.
    func reconnectLast() {
        guard !triedReconnect else { return }
        if let last = UserDefaults.standard.string(forKey: lastHRKey), let id = UUID(uuidString: last) {
            pendingHRReconnect = id
            if central == nil { central = CBCentralManager(delegate: self, queue: nil) } else { resumePendingReconnect() }
        }
        guard link == nil, let last = UserDefaults.standard.string(forKey: lastTrainerKey) else { triedReconnect = true; return }
        triedReconnect = true
        if last == "ant" {
            if ANTStick.isPlugged { connectANT() }
        } else if let id = UUID(uuidString: last) {
            pendingReconnect = id
            if central == nil { central = CBCentralManager(delegate: self, queue: nil) } else { resumePendingReconnect() }
        }
    }

    private func resumePendingReconnect() {
        if let id = pendingHRReconnect, let central, central.state == .poweredOn, hrPeripheral == nil {
            pendingHRReconnect = nil
            if let p = central.retrievePeripherals(withIdentifiers: [id]).first {
                peripherals[id] = p
                connectHR(id)
            }
        }
        guard let id = pendingReconnect, let central, central.state == .poweredOn,
              link == nil, peripheral == nil else { return }   // never take over a live link
        pendingReconnect = nil
        guard let p = central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        peripherals[id] = p
        connect(id)
    }

    func connect(_ id: UUID) {
        guard let p = peripherals[id], p != hrPeripheral else { return }
        disconnect()
        UserDefaults.standard.set(id.uuidString, forKey: lastTrainerKey)
        peripheral = p
        p.delegate = self
        status = .connecting(p.name ?? "Trainer")
        central?.connect(p)
        // CoreBluetooth never gives up on its own; a trainer that's asleep or held by another
        // app would leave us "connecting" forever.
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.peripheral == p, case .connecting = self.status else { return }
            self.peripheral = nil
            self.central?.cancelPeripheralConnection(p)
            self.status = .unavailable("Couldn't reach \(p.name ?? "the trainer") · pedal to wake it, or close other apps using it")
        }
        connectTimeout?.cancel()
        connectTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    // MARK: Heart-rate strap

    func connectHR(_ id: UUID) {
        guard let p = peripherals[id], p != peripheral else { return }
        disconnectHR()
        UserDefaults.standard.set(id.uuidString, forKey: lastHRKey)
        hrPeripheral = p
        p.delegate = self
        hrStatus = .connecting(p.name ?? "Heart rate")
        central?.connect(p)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.hrPeripheral == p, case .connecting = self.hrStatus else { return }
            self.hrPeripheral = nil
            self.central?.cancelPeripheralConnection(p)
            self.hrStatus = .unavailable("Couldn't reach \(p.name ?? "the strap") · wear it to wake it")
        }
    }

    func disconnectHR() {
        pendingHRReconnect = nil
        if let p = hrPeripheral {
            hrPeripheral = nil
            central?.cancelPeripheralConnection(p)
        }
        hrStatus = .disconnected
    }

    /// Forget the strap so it isn't reconnected on the next launch.
    func forgetHR() {
        disconnectHR()
        UserDefaults.standard.removeObject(forKey: lastHRKey)
    }

    func connectANT() {
        disconnect()
        guard ANT.networkKey != nil else {
            status = .unavailable("Add your ANT+ network key in Settings")
            return
        }
        UserDefaults.standard.set("ant", forKey: lastTrainerKey)
        let stick = ANTStick()
        stick.onSample = { [weak self] in self?.apply($0) }
        stick.onTrainerFound = { [weak self] in
            self?.status = .connected("Trainer (ANT+)")
            self?.sendTarget()
        }
        stick.onError = { [weak self] in
            self?.disconnect()
            self?.status = .unavailable($0)
        }
        ant = stick
        link = .ant
        status = .connecting("ANT+ — searching for trainer")
        stick.start()
        startResending()
    }

    func connectDemo() {
        disconnect()
        link = .demo
        status = .connected("Demo Trainer")
        let t = Timer(timeInterval: Self.demoInterval, repeats: true) { [weak self] _ in self?.demoStep() }
        RunLoop.main.add(t, forMode: .common)
        demoTimer = t
    }

    func disconnect() {
        wantScan = false
        isScanning = false
        pendingReconnect = nil
        central?.stopScan()
        demoTimer?.invalidate()
        demoTimer = nil
        connectTimeout?.cancel()
        ant?.stop()
        ant = nil
        if let p = peripheral {
            peripheral = nil
            central?.cancelPeripheralConnection(p)
        }
        ftmsControl = nil
        fecWrite = nil
        resetLinkState()
        resendTimer?.invalidate()
        resendTimer = nil
        link = nil
        targetPower = nil
        grade = 0
        power = 0
        live.reset()
        cadence = nil
        speedKmh = nil
        heartRate = nil
        status = .disconnected
    }

    // MARK: - Control

    /// ERG target in watts, or nil to release ERG and ride the simulated road grade.
    func setTargetPower(_ watts: Int?) {
        guard watts != targetPower else { return }
        targetPower = watts
        sendTarget()
    }

    /// Clears any ERG target and sends a flat road, even if we think that's already the state
    /// (another app may have left the trainer in ERG).
    func resetResistance() {
        targetPower = nil
        grade = 0
        sendTarget()
    }

    /// Road grade in percent for simulation mode (ignored while ERG is holding a target).
    func setGrade(_ percent: Double) {
        let g = (percent * 10).rounded() / 10
        guard g != grade else { return }
        grade = g
        if targetPower == nil { sendTarget() }
    }

    private func resetLinkState() {
        cpsState = CyclingPower.State()
        powerFromCPS = false
        ftmsQueue = []
        ftmsBusy = false
        ftmsTimeout?.cancel()
        controlDenied = false
    }

    /// ANT+ acknowledged messages can be dropped (pairing, busy channel), so FE-C links
    /// repeat the current command every 2 s — common practice for FE-C controllers.
    private func startResending() {
        resendTimer?.invalidate()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.sendTarget() }
        RunLoop.main.add(t, forMode: .common)
        resendTimer = t
    }

    private func sendTarget() {
        switch link {
        case .ftms:
            writeFTMS(targetPower.map(FTMS.targetPower) ?? FTMS.simulation(grade: grade))
        case .fec:
            writeFEC(targetPower.map { FEC.targetPower($0, channel: 5) } ?? FEC.simulation(grade: grade, channel: 5))
        case .ant:
            let ch = ANTStick.fecChannel
            ant?.send(targetPower.map { FEC.targetPower($0, channel: ch) } ?? FEC.simulation(grade: grade, channel: ch))
        default:
            break
        }
    }

    /// FTMS allows one control-point procedure at a time: queue writes and send the next
    /// once the trainer indicates a response (or after a timeout).
    private func writeFTMS(_ bytes: [UInt8]) {
        guard ftmsControl != nil, let op = bytes.first else { return }
        if op == 0x05 || op == 0x11 {
            // Only the latest target/grade matters, and it must go after control/start.
            ftmsQueue.removeAll { $0.first == 0x05 || $0.first == 0x11 }
        }
        ftmsQueue.append(bytes)
        pumpFTMS()
    }

    private func pumpFTMS() {
        guard !ftmsBusy, !ftmsQueue.isEmpty, let peripheral, let c = ftmsControl else { return }
        let bytes = ftmsQueue.removeFirst()
        ftmsBusy = true
        peripheral.writeValue(Data(bytes), for: c, type: .withResponse)
        let timeout = DispatchWorkItem { [weak self] in
            self?.ftmsBusy = false
            self?.pumpFTMS()
        }
        ftmsTimeout?.cancel()
        ftmsTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: timeout)
    }

    private func handleFTMSResponse(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 3, b[0] == 0x80 else { return }
        if b[1] == 0x00 { controlDenied = b[2] != 0x01 }   // 0x01 = success
        ftmsTimeout?.cancel()
        ftmsBusy = false
        pumpFTMS()
    }

    private func writeFEC(_ bytes: [UInt8]) {
        guard let peripheral, let c = fecWrite else { return }
        let type: CBCharacteristicWriteType = c.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(bytes), for: c, type: type)
    }

    // MARK: - Data

    private func apply(_ s: TrainerSample, fromCPS: Bool = false) {
        if fromCPS, s.power != nil { powerFromCPS = true }
        if let p = s.power, fromCPS || !powerFromCPS {
            power = p
            lastData = Date()
            live.push(p)
        }
        if let c = s.cadence { cadence = min(254, max(0, c)) }
        if let v = s.speedKmh { speedKmh = v }
        if let hr = s.heartRate, !strapIsLive { setHeartRate(hr) }
    }

    /// A connected strap beats the trainer's or ANT+'s own heart-rate reading.
    private var strapIsLive: Bool { Date().timeIntervalSince(lastStrapHeartRate) < 5 }

    private func setHeartRate(_ bpm: Int) {
        heartRate = bpm
        lastHeartRate = Date()
    }

    /// The demo sends 4 packets a second, like a Tacx on ANT+ FE-C.
    private static let demoInterval = 0.25

    #if DEBUG
    /// One simulated second of packets.
    func debugDemoStep() { for _ in 0..<4 { demoStep() } }
    #endif

    private func demoStep() {
        demoTick += Self.demoInterval
        // In sim mode the demo rider pushes harder uphill.
        let wanted = Double(targetPower ?? 165 + Int(35 * sin(demoTick / 25)) + Int(grade * 15))
        demoPower += (wanted - demoPower) * 0.12          // trainers ramp into ERG targets
        let p = max(0, Int(demoPower + Double.random(in: -10...10)))
        apply(TrainerSample(
            power: p,
            cadence: 86 + Int.random(in: -3...3),
            speedKmh: nil,
            heartRate: 120 + p / 6 + Int.random(in: -1...1)
        ))
    }
}

// MARK: - CoreBluetooth

extension TrainerManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            resumePendingReconnect()
            if let p = peripheral, p.state == .disconnected { central.connect(p) }   // Bluetooth came back
            beginScanIfReady()
        case .poweredOff: bluetoothUnavailable("Bluetooth is off")
        case .unauthorized: bluetoothUnavailable("Bluetooth access denied — allow it in System Settings › Privacy")
        case .unsupported: bluetoothUnavailable("Bluetooth is not supported on this Mac")
        default: break
        }
    }

    /// Bluetooth trouble only affects the status of Bluetooth links (or no link) — not ANT+ or Demo.
    private func bluetoothUnavailable(_ why: String) {
        isScanning = false
        switch link {
        case .ant, .demo: break
        default: status = .unavailable(why)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi: NSNumber) {
        let services = ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let name = ad[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? ""
        var protocols: [String] = []
        if services.contains(BLE.ftms) { protocols.append("FTMS") }
        if services.contains(BLE.tacxFEC) { protocols.append("FE-C") }
        if services.contains(BLE.cyclingPower) { protocols.append("Power") }
        let isTrainer = services.contains(BLE.ftms) || services.contains(BLE.tacxFEC)
        if services.contains(BLE.heartRate) && !isTrainer {
            peripherals[p.identifier] = p
            let item = DiscoveredTrainer(id: p.identifier, name: name.isEmpty ? "Heart-rate strap" : name,
                                         rssi: rssi.intValue, protocols: "Heart rate")
            if let i = discoveredHR.firstIndex(where: { $0.id == item.id }) { discoveredHR[i] = item } else { discoveredHR.append(item) }
            return
        }
        let trainerNames = ["tacx", "neo", "flux", "flow", "kickr", "wahoo", "elite", "saris"]
        guard !protocols.isEmpty || trainerNames.contains(where: name.lowercased().contains) else { return }

        peripherals[p.identifier] = p
        let item = DiscoveredTrainer(
            id: p.identifier,
            name: name.isEmpty ? "Unknown trainer" : name,
            rssi: rssi.intValue,
            protocols: protocols.joined(separator: " · ")
        )
        if let i = discovered.firstIndex(where: { $0.id == item.id }) {
            discovered[i] = item
        } else {
            discovered.append(item)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        if p == hrPeripheral { p.discoverServices([BLE.heartRate]); return }
        p.discoverServices([BLE.ftms, BLE.tacxFEC, BLE.cyclingPower, BLE.heartRate])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if p == hrPeripheral {
            hrPeripheral = nil
            hrStatus = .unavailable("Could not connect to \(p.name ?? "strap")")
            return
        }
        guard p == peripheral else { return }
        peripheral = nil
        status = .unavailable("Could not connect to \(p.name ?? "trainer")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        // Unexpected drop: keep trying. A user disconnect clears `peripheral` first.
        if p == hrPeripheral {
            hrStatus = .connecting(p.name ?? "Heart rate")
            central.connect(p)
            return
        }
        guard p == peripheral else { return }
        ftmsControl = nil
        fecWrite = nil
        resetLinkState()
        status = .connecting(p.name ?? "Trainer")
        central.connect(p)
    }
}

extension TrainerManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let services = p.services ?? []
        func service(_ id: CBUUID) -> CBService? { services.first { $0.uuid == id } }

        if p == hrPeripheral {
            guard let s = service(BLE.heartRate) else {
                hrPeripheral = nil
                central?.cancelPeripheralConnection(p)
                hrStatus = .unavailable("\(p.name ?? "Device") has no heart-rate service")
                return
            }
            p.discoverCharacteristics([BLE.heartRateMeasurement], for: s)
            hrStatus = .connected(p.name ?? "Heart rate")
            return
        }

        // Prefer FTMS, then Tacx FE-C, then a plain power service.
        if let s = service(BLE.ftms) {
            link = .ftms
            p.discoverCharacteristics([BLE.indoorBikeData, BLE.ftmsControlPoint], for: s)
            // Many trainers stream the power-meter service faster than FTMS bike data.
            if let cps = service(BLE.cyclingPower) { p.discoverCharacteristics([BLE.cyclingPowerMeasurement], for: cps) }
        } else if let s = service(BLE.tacxFEC) {
            link = .fec
            p.discoverCharacteristics([BLE.tacxFECRead, BLE.tacxFECWrite], for: s)
            startResending()
        } else if let s = service(BLE.cyclingPower) {
            link = .power
            p.discoverCharacteristics([BLE.cyclingPowerMeasurement], for: s)
        }
        if let s = service(BLE.heartRate) {
            p.discoverCharacteristics([BLE.heartRateMeasurement], for: s)
        }
        guard link != nil else {
            // Something with a trainer-like name but no power or control service (e.g. a remote).
            let name = p.name ?? "Device"
            peripheral = nil
            central?.cancelPeripheralConnection(p)
            status = .unavailable("\(name) has no trainer service")
            return
        }
        connectTimeout?.cancel()
        status = .connected(p.name ?? "Trainer")
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] {
            switch c.uuid {
            case BLE.indoorBikeData, BLE.cyclingPowerMeasurement, BLE.tacxFECRead, BLE.heartRateMeasurement:
                p.setNotifyValue(true, for: c)
            case BLE.ftmsControlPoint:
                ftmsControl = c
                p.setNotifyValue(true, for: c)   // indications must be on before writing
            case BLE.tacxFECWrite:
                fecWrite = c
                sendTarget()   // restore ERG target or road grade after (re)connecting
            default:
                break
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == BLE.ftmsControlPoint, c.isNotifying else { return }
        writeFTMS(FTMS.requestControl)
        writeFTMS(FTMS.start)
        sendTarget()   // restore ERG target or road grade after (re)connecting
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let data = c.value else { return }
        switch c.uuid {
        case BLE.indoorBikeData: apply(FTMS.parseIndoorBike(data))
        case BLE.cyclingPowerMeasurement: apply(CyclingPower.parse(data, state: &cpsState), fromCPS: true)
        case BLE.tacxFECRead: apply(FEC.parse(data))
        case BLE.heartRateMeasurement:
            guard let hr = HeartRate.parse(data) else { break }
            if p == hrPeripheral {
                lastStrapHeartRate = Date()
                setHeartRate(hr)
            } else if !strapIsLive {
                setHeartRate(hr)
            }
        case BLE.ftmsControlPoint: handleFTMSResponse(data)
        default: break
        }
    }
}
