import SwiftUI

struct RideView: View {
    let onFinish: (RideRecord?) -> Void

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var trainer: TrainerManager
    @Environment(\.theme) private var theme
    @Environment(\.units) private var units
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var session: RideSession
    @State private var confirmEnd = false
    @State private var showSettings = false
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var activity: Any?
    @State private var lapToast: RideSession.LapSummary?
    @State private var startCountdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var rides: RideStore

    init(session: RideSession, onFinish: @escaping (RideRecord?) -> Void) {
        self.onFinish = onFinish
        _session = StateObject(wrappedValue: session)
    }

    init(config: RideConfig, settings: AppSettings, trainer: TrainerManager, onFinish: @escaping (RideRecord?) -> Void) {
        self.onFinish = onFinish
        _session = StateObject(wrappedValue: RideSession(
            workout: config.workout, route: config.route, goal: config.goal, settings: settings, trainer: trainer
        ))
    }

    var body: some View {
        hud
            // Settings apply mid-ride, so ERG can be switched off or FTP corrected without ending the ride.
            .onChange(of: settings.ftp) { session.apply(settings) }
            .onChange(of: settings.riderWeight) { session.apply(settings) }
            .onChange(of: settings.units) { session.apply(settings) }
            .onChange(of: settings.zones) { session.apply(settings) }
            .onChange(of: settings.ergMode) { session.apply(settings) }
            .onChange(of: settings.autoPause) { session.apply(settings) }
            .onChange(of: settings.soundCues) { session.apply(settings) }
            #if os(macOS)
            .disabled(showSettings)   // keeps ride shortcuts (Space, Esc) from firing behind the modal
            // In-window modal like on the home screen; the ride keeps running behind it.
            .overlay {
                if showSettings {
                    ZStack {
                        Color.black.opacity(0.28)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { showSettings = false }
                        settingsSheet
                            .background(theme.background)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: .black.opacity(0.25), radius: 40, y: 16)
                            .padding(24)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.16), value: showSettings)
            #else
            .sheet(isPresented: $showSettings) { settingsSheet.preferredColorScheme(settings.colorScheme) }
            #endif
    }

    private var hud: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 1.15
            let s = min(geo.size.width / (wide ? 1400 : 800), geo.size.height / 900)   // layout scale
            ZStack {
                HUDBackground()
                VStack(spacing: 14 * s) {
                    controlBar(scale: s)
                    if wide {
                        HStack(spacing: 14 * s) {
                            VStack(spacing: 14 * s) {
                                PowerHero(session: session, live: trainer.live, scale: s).layoutPriority(1)
                                detailPanel(scale: s).frame(height: 230 * s)
                            }
                            .frame(width: geo.size.width * 0.56)
                            metricsGrid(scale: s, columns: 2)
                        }
                    } else {
                        PowerHero(session: session, live: trainer.live, scale: s).layoutPriority(1)
                        metricsGrid(scale: s, columns: geo.size.width < 600 ? 2 : 4)
                            .frame(height: (geo.size.width < 600 ? 520 : 260) * s)
                        detailPanel(scale: s).frame(height: 210 * s)
                    }
                    if let progress = session.progress {
                        GoalProgressBar(progress: progress, title: session.progressTitle, detail: session.progressRemaining)
                    }
                }
                .padding(20 * max(0.6, s))
                .padding(.top, 10)

                stateOverlay(scale: s)

                if let lap = lapToast {
                    VStack {
                        Text(theme.label("Lap \(lap.number) · \(Fmt.clock(lap.time)) · \(lap.avgPower) W · \(units.speedLabel(lap.avgSpeedKmh))"))
                            .font(theme.labelFont(22 * s + 6))
                            .tracking(theme.labelTracking)
                            .foregroundStyle(theme.background)
                            .padding(.horizontal, 26)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: theme.cornerRadius).fill(theme.accent).glow(theme.accent, theme))
                            .padding(.top, 70 * s)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
        }
        .onContinuousHover { _ in showControls() }
        .onTapGesture { showControls() }
        .onChange(of: session.lapNumber) { _, _ in
            // Workout steps lap on their own; only laps the rider takes get a toast.
            guard session.lastLapManual, let lap = session.lastLap else { return }
            withAnimation(.snappy) { lapToast = lap }
            Task {
                try? await Task.sleep(for: .seconds(6))
                if lapToast?.number == lap.number { withAnimation { lapToast = nil } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Platform.willTerminate)) { _ in
            finish()   // quitting mid-ride still saves it
        }
        .background {
            // Esc leaves full screen first; outside full screen it asks to end the ride.
            Button("") { escape() }.keyboardShortcut(.escape, modifiers: []).opacity(0)
        }
        .onChange(of: scenePhase) { _, phase in
            // iOS may kill a backgrounded app without notice: pause and save what we have.
            // (macOS reports .background when the app is merely hidden — keep riding there.)
            guard !Platform.isMac, phase == .background else { return }
            if session.state == .running { session.togglePause() }
            if let record = session.checkpoint() { rides.save(record) }
        }
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .confirmationDialog("End ride?", isPresented: $confirmEnd) {
            Button("End & save") { finish() }
            Button("Discard ride", role: .destructive) { finish(save: false) }
        } message: {
            Text("\(Fmt.clock(session.elapsed)) · \(units.distanceLabel(session.distanceKm)) · \(session.avgPower) W avg")
        }
    }

    private var settingsSheet: some View {
        SettingsView()
            .environment(\.theme, theme)
            .environment(\.units, settings.units)
            .environment(\.dismissSheet, { showSettings = false })
            .focusEffectDisabled()
    }

    // MARK: - Panels

    private func controlBar(scale s: CGFloat) -> some View {
        HStack(spacing: 10) {
            HUDLabel(text: session.title, size: 14, color: theme.primary)
            // Plain words: quiet when all is well, red only when something needs attention.
            HUDLabel(text: trainerLabel, size: 12, color: trainerNeedsAttention ? theme.high : theme.dim)
            Spacer()
            ViewThatFits(in: .horizontal) {
                controlButtons
                ScrollView(.horizontal, showsIndicators: false) { controlButtons }
            }
        }
        // Fade out rather than remove so keyboard shortcuts keep working.
        .opacity(controlsVisible ? 1 : 0)
        .animation(.easeInOut(duration: 0.3), value: controlsVisible)
    }

    private var controlButtons: some View {
        HStack(spacing: 10) {
                if session.workout != nil {
                    Button("−5%") { session.nudgeIntensity(-0.05) }.keyboardShortcut(.downArrow, modifiers: [])
                    Text("\(Int((session.intensity * 100).rounded()))%")
                        .font(theme.numberFont(14))
                        .foregroundStyle(session.intensity == 1 ? theme.dim : theme.accent)
                    Button("+5%") { session.nudgeIntensity(0.05) }.keyboardShortcut(.upArrow, modifiers: [])
                    Button("Skip ⏭") { session.skipStep() }.keyboardShortcut("n", modifiers: [])
                }
                Button("Lap") { session.lap() }.keyboardShortcut("l", modifiers: [])
                Button(session.state == .ready ? "Start" : session.state == .paused ? "Resume" : "Pause") {
                    session.state == .ready ? beginRide() : session.togglePause()
                }
                .keyboardShortcut(.space, modifiers: [])
                if Platform.isMac {
                    Button("Full screen") { toggleFullScreen() }
                        .keyboardShortcut("f", modifiers: [])
                }
                Button("Settings") { showSettings = true }.keyboardShortcut(",", modifiers: .command)
                Button("End") { session.state == .ready ? finish(save: false) : (confirmEnd = true) }
        }
        .buttonStyle(HUDButtonStyle())
        .fixedSize()
    }

    private var trainerNeedsAttention: Bool {
        !trainer.isConnected || trainer.controlDenied || (!trainer.canControl && trainer.targetPower != nil)
    }

    private var trainerLabel: String {
        guard trainer.isConnected else { return "No trainer connected" }
        var parts = [trainerName]
        if trainer.controlDenied {
            parts.append("control refused — close other trainer apps")
        } else if !trainer.canControl, trainer.targetPower != nil {
            parts.append("no ERG control on this link")
        } else if let t = trainer.targetPower {
            parts.append("ERG \(t) W")
        } else if session.simulatesRoad {
            parts.append(String(format: "sim %+.1f%%", trainer.grade))
        }
        return parts.joined(separator: " · ")
    }

    private var trainerName: String {
        if case .connected(let name) = trainer.status { return name }
        return trainer.link?.rawValue ?? "Trainer"
    }

    @ViewBuilder
    private func detailPanel(scale s: CGFloat) -> some View {
        detailContent(scale: s)
            .overlay {
                if let c = session.countdown { countdownBanner(c, scale: s) }
            }
    }

    /// Big "next step in N" panel shown over the step details as an effort change approaches.
    private func countdownBanner(_ c: RideSession.Countdown, scale s: CGFloat) -> some View {
        let color = c.harder ? theme.high : theme.inZone
        return HStack(spacing: 24 * s) {
            VStack(alignment: .leading, spacing: 6) {
                HUDLabel(text: c.harder ? "Get ready" : "Almost done", size: 14 * s + 4, color: theme.dim)
                Text(c.title + " in")
                    .font(theme.labelFont(30 * s + 8))
                    .foregroundStyle(theme.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            Spacer()
            Text("\(c.seconds)")
                .font(theme.numberFont(140 * s + 20))
                .foregroundStyle(color)
                .glow(color, theme)
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy, value: c.seconds)
        }
        .padding(.horizontal, 28 * s + 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: theme.cornerRadius).fill(theme.background))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).stroke(color, lineWidth: 2))
        .transition(.opacity)
    }

    @ViewBuilder
    private func detailContent(scale s: CGFloat) -> some View {
        if let workout = session.workout {
            VStack(alignment: .leading, spacing: 10 * s) {
                if let pos = session.position {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HUDLabel(text: "Step \(pos.index + 1)/\(workout.steps.count)", size: 11 * s + 3)
                            Text(pos.step.name).font(theme.labelFont(22 * s + 4)).foregroundStyle(theme.primary)
                            if let next = session.nextStep {
                                let w = next.watts(ftp: session.ftp, scale: session.intensity)
                                Text("Next · \(next.name) · \(Fmt.clock(next.duration)) @ \(w.lowerBound)–\(w.upperBound) W")
                                    .font(theme.labelFont(12 * s + 3))
                                    .foregroundStyle(theme.dim)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            HUDLabel(text: "Step left", size: 11 * s + 3)
                            Text(Fmt.clock(pos.remaining))
                                .font(theme.numberFont(64 * s + 10))
                                .foregroundStyle(pos.remaining <= 5 ? theme.high : theme.accent)
                                .glow(theme.accent, theme, scale: 0.6)
                                .contentTransition(.numericText(countsDown: true))
                        }
                    }
                } else {
                    Text(theme.label("Workout complete — keep riding or end"))
                        .font(theme.labelFont(20 * s + 4)).foregroundStyle(theme.inZone)
                }
                WorkoutProfile(workout: workout, time: session.workoutTime, currentIndex: session.position?.index,
                               zoneColors: true, ftp: session.ftp, scale: session.intensity)
            }
            .hudPanel()
        } else if !session.route.isFlat {
            VStack(alignment: .leading, spacing: 8 * s) {
                HStack(alignment: .firstTextBaseline) {
                    HUDLabel(text: "\(session.route.name) · grade", size: 11 * s + 3)
                    Text(String(format: "%+.1f%%", session.grade))
                        .font(theme.numberFont(40 * s + 10))
                        .foregroundStyle(session.grade > 3 ? theme.high : session.grade < -1 ? theme.low : theme.primary)
                        .glow(theme.primary, theme, scale: 0.4)
                    Spacer()
                    HUDLabel(text: "↑ \(units.elevationLabel(session.elevationGain)) · alt \(units.elevationLabel(session.altitude))", size: 11 * s + 3, color: theme.dim)
                }
                RouteProfile(route: session.route, distance: session.distanceKm * 1000)
            }
            .hudPanel()
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HUDLabel(text: "Power · last 5 min", size: 11 * s + 3)
                PowerGraph(watts: session.watts, target: session.targetRange)
            }
            .hudPanel()
        }
    }

    private func metricsGrid(scale s: CGFloat, columns: Int) -> some View {
        let size = 54 * s + 8
        let tiles: [AnyView] = [
            AnyView(MetricView(
                label: "Time", value: Fmt.clock(session.elapsed), size: size,
                footnote: Date().formatted(date: .omitted, time: .shortened)   // time of day; HUD refreshes every second
            )),
            AnyView(MetricView(
                label: "Distance", value: units.distanceText(session.distanceKm), unit: units.distanceUnit, size: size,
                footnote: [
                    session.lapNumber > 1 ? "Lap \(session.lapNumber) · \(units.distanceLabel(session.lapDistanceKm))" : nil,
                    session.distanceETA.map { "ETA \(Fmt.clock($0))" },
                    session.route.isFlat ? nil : "↑ \(units.elevationLabel(session.elevationGain))",
                ].compactMap { $0 }.joined(separator: " · ").nilIfEmpty
            )),
            AnyView(MetricView(
                label: "Speed", value: units.speedText(session.speedKmh), unit: units.speedUnit, size: size,
                footnote: "\(units.speedLabel(session.avgSpeedKmh)) avg"
            )),
            AnyView(MetricView(
                label: "Avg", value: "\(session.avgPower)", unit: "W", size: size,
                footnote: "\(Int(session.kcal)) kcal"
            )),
            AnyView(MetricView(
                label: "NP", value: session.normalizedPower.map(String.init) ?? "--", unit: "W", size: size,
                footnote: session.intensityFactor.map { String(format: "IF %.2f · TSS %d", $0, session.tss) }
            )),
            AnyView(MetricView(
                label: "Lap \(session.lapNumber)", value: Fmt.clock(session.lapTime), size: size,
                footnote: "\(session.lapAvgPower) W · \(units.speedLabel(session.lapAvgSpeedKmh)) · \(units.distanceLabel(session.lapDistanceKm))"
            )),
            AnyView(MetricView(
                label: "Cadence", value: session.cadence.map(String.init) ?? "--", unit: "rpm", size: size,
                footnote: session.avgCadence.map { "\($0) rpm avg" }
            )),
            AnyView(MetricView(
                label: "Heart rate", value: session.heartRate.map(String.init) ?? "--", unit: "bpm", size: size,
                color: session.heartRate == nil ? theme.dim : nil,
                footnote: heartRateFootnote
            )),
        ]
        let rows = stride(from: 0, to: tiles.count, by: columns).map { Array(tiles[$0..<min($0 + columns, tiles.count)]) }
        return VStack(spacing: 14 * s) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 14 * s) {
                    ForEach(rows[r].indices, id: \.self) { rows[r][$0] }
                }
            }
        }
    }

    /// Heart-rate zone (from Settings) plus the ride average.
    private var heartRateFootnote: String? {
        let zone = session.heartRate.flatMap(session.zones.heartZone).map { "Z\($0) \(Zones.heartNames[$0 - 1])" }
        let avg = session.avgHeartRate.map { "\($0) bpm avg" }
        let parts = [zone, avg].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// A soft card so start/pause overlays lift slightly off the HUD behind them.
    private var overlayCard: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return shape
            .fill(theme.background.opacity(0.85))
            .overlay(shape.fill(theme.primary.opacity(0.035)))
            .shadow(color: .black.opacity(0.10), radius: 28, y: 10)
    }

    @ViewBuilder
    private func stateOverlay(scale s: CGFloat) -> some View {
        switch session.state {
        case .ready:
            VStack(spacing: 26) {
                if let n = startCountdown {
                    Text("\(n)")
                        .font(theme.numberFont(200 * s + 40))
                        .foregroundStyle(theme.accent)
                        .glow(theme.accent, theme)
                        .contentTransition(.numericText(countsDown: true))
                } else {
                    Button(theme.label("Start")) { beginRide() }
                        .buttonStyle(HUDButtonStyle(prominent: true))
                        .scaleEffect(1.4)
                        .padding(.vertical, 10)   // scaleEffect doesn't grow the layout; reserve the extra height
                    HUDLabel(text: "Space to start · L lap · F full screen · Esc exit full screen", color: theme.dim)
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 26)
            .background(overlayCard)
        case .paused, .autoPaused:
            Text(theme.label(session.state == .paused ? "Paused" : "Auto-paused · start pedalling"))
                .font(theme.labelFont(30 * s + 8))
                .tracking(theme.labelTracking * 2)
                .foregroundStyle(theme.accent)
                .glow(theme.accent, theme)
                .padding(.horizontal, 32)
                .padding(.vertical, 24)
                .background(overlayCard)
                .allowsHitTesting(false)
        default:
            EmptyView()
        }
    }

    // MARK: - Lifecycle

    /// Workouts get a 3-2-1 so you're pedalling when the first step starts; free rides start at once.
    private func beginRide() {
        guard session.workout != nil else { return session.start() }
        guard startCountdown == nil else { return }
        startCountdown = 3
        if settings.soundCues { Cue.countdown.play() }
        countdownTask = Task {
            for n in [2, 1] {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                withAnimation { startCountdown = n }
                if settings.soundCues { Cue.countdown.play() }
            }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            startCountdown = nil
            session.start()
            if settings.soundCues { Cue.stepStart.play() }
        }
    }

    private func toggleFullScreen() {
        // Leaving full screen must not leave a pending auto-hide behind.
        hideTask?.cancel()
        controlsVisible = true
        Platform.toggleFullScreen()
    }

    private func escape() {
        if isFullscreen {
            toggleFullScreen()
        } else {
            session.state == .ready ? finish(save: false) : (confirmEnd = true)
        }
    }

    private func showControls() {
        controlsVisible = true
        hideTask?.cancel()
        guard isFullscreen else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            controlsVisible = false
            Platform.hideCursorUntilMouseMoves()
        }
    }

    private var isFullscreen: Bool { Platform.isFullScreen }

    private func begin() {
        activity = Platform.preventSleep()
        // Full screen is only ever toggled by the rider (F, the button or the window control).
        showControls()
    }

    private func end() {
        countdownTask?.cancel()
        // Window closed mid-ride: save it and release the trainer instead of losing it.
        if session.state != .finished { finish() }
        Platform.allowSleep(activity)
        activity = nil
    }

    private func finish(save: Bool = true) {
        guard session.state != .finished else { return }
        countdownTask?.cancel()
        let record = session.finish()
        onFinish(save ? record : nil)
    }
}
