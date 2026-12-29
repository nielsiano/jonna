import SwiftUI

struct HomeView: View {
    let onStart: (RideConfig) -> Void

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var trainer: TrainerManager
    @EnvironmentObject private var workoutStore: WorkoutStore
    @EnvironmentObject private var rideStore: RideStore
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private enum Mode: String, CaseIterable { case free = "Free Ride", workout = "Workout" }

    private enum Sheet: Identifiable {
        case trainer, settings, history, builder(Workout?)
        var id: String {
            switch self {
            case .trainer: "trainer"
            case .settings: "settings"
            case .history: "history"
            case .builder(let w): "builder-\(w?.id ?? "new")"
            }
        }
    }

    @AppStorage("homeMode") private var mode: Mode = .free
    @AppStorage("goalKind") private var goalKind: RideGoal.Kind = .time
    @AppStorage("goalValue") private var goalValue = 60.0
    @AppStorage("selectedWorkout") private var selectedWorkoutID = ""
    @AppStorage("routeID") private var routeID = Routes.flat.id
    @State private var sheet: Sheet?
    @State private var logoPlayed = false

    private var selectedWorkout: Workout? { workoutStore.all.first { $0.id == selectedWorkoutID } }

    var body: some View {
        GeometryReader { geo in
            // Fill the window edge to edge (margins grow with it). Start lives in a bar pinned to
            // the bottom so it stays reachable while scrolling a long workout list.
            let margin = max(32, geo.size.width * 0.04)
            let h = geo.size.height
            VStack(spacing: 0) {
                HUDScroll {
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        trainerPanel
                        modePicker
                        if mode == .free {
                            routePanel(height: h)
                            goalPanel(height: h)
                        } else {
                            workoutList(width: geo.size.width - 2 * margin)
                        }
                    }
                    .padding(.horizontal, margin)
                    .padding(.top, 32)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                startBar(margin: margin)
            }
        }
        .background(HUDBackground())
        .background {
            // Esc leaves full screen on the home screen.
            Button("") { exitFullScreen() }
                .keyboardShortcut(.escape, modifiers: [])
                .opacity(0)
        }
        .disabled(sheet != nil)   // keeps home shortcuts (Return, Esc) from firing behind a modal
        .onAppear { trainer.reconnectLast() }
        #if os(macOS)
        // In-window modal instead of a system sheet, so a click on the backdrop closes it.
        .overlay {
            if let sheet {
                ZStack {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { self.sheet = nil }
                    sheetContent(sheet)
                        .background(theme.background)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 40, y: 16)
                        .padding(24)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.16), value: sheet?.id)
        #else
        .sheet(item: $sheet) { sheetContent($0).preferredColorScheme(settings.colorScheme) }
        #endif
    }

    private func sheetContent(_ sheet: Sheet) -> some View {
        Group {
            switch sheet {
            case .trainer: TrainerSheet()
            case .settings: SettingsView()
            case .history: HistoryView()
            case .builder(let w): WorkoutBuilderView(editing: w) { selectedWorkoutID = $0.id }
            }
        }
        .environment(\.theme, theme)
        .environment(\.units, settings.units)
        .environment(\.dismissSheet, { self.sheet = nil })
        .focusEffectDisabled()
    }

    // MARK: - Sections

    private var header: some View {
        // Wide: title left, buttons right. Narrow (iPhone): buttons under the title.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                titleBlock
                Spacer(minLength: 24)
                headerButtons
            }
            VStack(alignment: .leading, spacing: 14) {
                titleBlock
                headerButtons
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Logo(played: $logoPlayed)
            HUDLabel(text: "Power HUD · FTP \(settings.ftp) W", color: theme.dim)
            HUDLabel(text: weekSummary, color: theme.label)
        }
        .fixedSize()
    }

    private var headerButtons: some View {
        HStack {
            Button("History") { sheet = .history }.buttonStyle(HUDButtonStyle())
            Button("Settings") { sheet = .settings }.buttonStyle(HUDButtonStyle())
                .keyboardShortcut(",", modifiers: .command)
        }
        .fixedSize()
    }

    /// Average speed across recent saved rides, for a pre-ride time estimate.
    private var usualSpeedKmh: Double? {
        let rides = rideStore.rides.prefix(20)
        let time = rides.reduce(0) { $0 + $1.movingTime }
        guard time >= 600 else { return nil }
        return rides.reduce(0) { $0 + $1.distanceKm } / Double(time) * 3600
    }

    private func goalStepper(height h: CGFloat) -> some View {
        HStack(spacing: 24) {
            Button("−") { goalValue = max(goalKind.range.lowerBound, goalValue - goalKind.step) }
                .buttonStyle(HUDButtonStyle())
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(Int(goalValue))")
                    .font(theme.numberFont(max(64, h * 0.12)))
                    .foregroundStyle(theme.primary)
                    .glow(theme.primary, theme, scale: 0.5)
                    .contentTransition(.numericText())
                Text(goalKind.unit(settings.units)).font(theme.labelFont(20)).foregroundStyle(theme.dim)
            }
            .frame(minWidth: 160)
            Button("+") { goalValue = min(goalKind.range.upperBound, goalValue + goalKind.step) }
                .buttonStyle(HUDButtonStyle())
        }
        .fixedSize()
    }

    private var weekSummary: String {
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: Date())
        let rides = rideStore.rides.filter { week?.contains($0.start) ?? false }
        guard !rides.isEmpty else { return "This week · no rides yet" }
        let time = rides.reduce(0) { $0 + $1.movingTime }
        let km = rides.reduce(0) { $0 + $1.distanceKm }
        let distance = "\(Int(settings.units.distance(km))) \(settings.units.distanceUnit)"
        let tss = rides.reduce(0) { $0 + $1.tss }
        return "This week · \(rides.count) \(rides.count == 1 ? "ride" : "rides") · \(Fmt.duration(time)) · \(distance) · TSS \(tss)"
    }

    private var trainerPanel: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HUDLabel(text: "Trainer")
                Text(statusText).font(theme.labelFont(15)).foregroundStyle(theme.primary)
                if let hr = heartRateText {
                    Text(hr).font(theme.labelFont(12)).foregroundStyle(theme.dim)
                }
            }
            Spacer()
            if trainer.isConnected {
                LiveWatts(live: trainer.live)
                Text("W").font(theme.labelFont(14)).foregroundStyle(theme.dim)
                Button("Devices") { sheet = .trainer }.buttonStyle(HUDButtonStyle())
                Button("Disconnect") { trainer.disconnect() }.buttonStyle(HUDButtonStyle())
            } else {
                Button("Connect") { sheet = .trainer }.buttonStyle(HUDButtonStyle())
            }
        }
        .hudPanel(padding: 18)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var statusText: String {
        switch trainer.status {
        case .disconnected: "Not connected"
        case .unavailable(let why): why
        case .scanning: "Scanning…"
        case .connecting(let name): "Connecting · \(name)"
        case .connected(let name): trainer.link == .demo ? name : "\(name) · \(trainer.link?.rawValue ?? "")"
        }
    }

    private var heartRateText: String? {
        switch trainer.hrStatus {
        case .connected(let name): "Heart rate · \(name)"
        case .connecting(let name): "Heart rate · connecting \(name)"
        default: nil
        }
    }

    private var modePicker: some View {
        HStack(spacing: 12) {
            ForEach(Mode.allCases, id: \.self) { m in
                Button { mode = m } label: {
                    Text(theme.label(m.rawValue))
                        .font(theme.labelFont(16))
                        .tracking(theme.labelTracking)
                        .foregroundStyle(mode == m ? theme.accent : theme.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .hudPanel(highlight: mode == m ? theme.accent : theme.stroke.opacity(0.3), padding: 10)
                }
                .buttonStyle(HoverPlainButtonStyle())
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Panels grow with the window so a full-screen home fills the screen instead of leaving a gap.
    private func routePanel(height h: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HUDLabel(text: "Route")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { routeCards(height: h) }
                VStack(spacing: 10) { routeCards(height: max(30, h * 0.05)) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func routeCards(height h: CGFloat) -> some View {
                ForEach(Routes.all) { route in
                    let selected = route.id == routeID
                    Button { routeID = route.id } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(route.name).font(theme.labelFont(15)).foregroundStyle(theme.primary)
                                Spacer()
                                if !route.isFlat {
                                    Text("↑ \(settings.units.elevationLabel(route.climb))").font(theme.labelFont(11)).foregroundStyle(theme.accent)
                                }
                            }
                            Text(route.summary(settings.units)).font(theme.labelFont(11)).foregroundStyle(theme.dim).lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            RouteProfile(route: route).frame(height: max(30, h * 0.1))
                        }
                        .hudPanel(highlight: selected ? theme.accent : theme.stroke.opacity(0.25), padding: 12)
                    }
                    .buttonStyle(HoverPlainButtonStyle())
                }
    }

    private func goalPanel(height h: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HUDLabel(text: "Ride goal")
            HStack(spacing: 10) {
                ForEach(RideGoal.Kind.allCases) { kind in
                    Button(theme.label(kind.rawValue)) {
                        if kind != goalKind {
                            goalKind = kind
                            goalValue = kind.defaultValue
                        }
                    }
                    .buttonStyle(HUDButtonStyle(prominent: false))
                    .opacity(goalKind == kind ? 1 : 0.45)
                }
            }
            if goalKind != .none {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) {
                        goalStepper(height: h)
                        GoalSlider(value: $goalValue, range: goalKind.range, step: goalKind.step)
                            .frame(minWidth: 240)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        goalStepper(height: h * 0.7)
                        GoalSlider(value: $goalValue, range: goalKind.range, step: goalKind.step)
                    }
                }
                .animation(.snappy, value: goalValue)
                if goalKind == .distance, let speed = usualSpeedKmh {
                    Text("≈ \(Fmt.duration(Int(settings.units.kilometres(goalValue) / speed * 3600))) at your usual \(settings.units.speedLabel(speed))")
                        .font(theme.labelFont(13))
                        .foregroundStyle(theme.dim)
                }
            } else {
                Text("Open ride — no goal, just ride.").font(theme.labelFont(14)).foregroundStyle(theme.dim)
            }
        }
        .hudPanel(padding: 22)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func workoutList(width: CGFloat) -> some View {
        // As many 260 pt cards as fit, but no more columns than the biggest category needs,
        // so rows stretch across the screen instead of leaving an empty right side.
        let fit = max(1, Int((width + 14) / (260 + 14)))
        let largest = WorkoutCategory.allCases.map { c in workoutStore.all.filter { $0.category == c }.count + (c == .custom ? 1 : 0) }.max() ?? 1
        let columns = max(1, min(fit, max(3, largest)))
        return VStack(alignment: .leading, spacing: 18) {
            ForEach(WorkoutCategory.allCases) { category in
                let items = workoutStore.all.filter { $0.category == category }
                if !items.isEmpty || category == .custom {
                    HUDLabel(text: category.rawValue, size: 13)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: columns), spacing: 14) {
                        ForEach(items) { workoutCard($0) }
                        if category == .custom { newWorkoutCard }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func workoutCard(_ w: Workout) -> some View {
        let selected = w.id == selectedWorkoutID
        return Button { selectedWorkoutID = w.id } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(w.name).font(theme.labelFont(15)).foregroundStyle(theme.primary)
                    Spacer()
                    Text(Fmt.duration(w.duration)).font(theme.labelFont(12)).foregroundStyle(theme.accent)
                }
                Text(w.summary).font(theme.labelFont(11)).foregroundStyle(theme.dim).lineLimit(2, reservesSpace: true)
                WorkoutProfile(workout: w, zoneColors: true, ftp: settings.ftp).frame(height: 40)
                Text("TSS \(w.plannedTSS) · \(Int(Double(settings.ftp) * (w.steps.map(\.high).max() ?? 1))) W peak")
                    .font(theme.labelFont(10))
                    .foregroundStyle(theme.dim)
            }
            .hudPanel(highlight: selected ? theme.accent : theme.stroke.opacity(0.25), padding: 14)
        }
        .buttonStyle(HoverPlainButtonStyle())
        .contextMenu {
            if w.isCustom {
                Button("Edit") { sheet = .builder(w) }
                Button("Delete", role: .destructive) { workoutStore.delete(w) }
            } else {
                Button("Duplicate & edit") {
                    var copy = w
                    copy.id = UUID().uuidString
                    copy.name += " (copy)"
                    copy.category = .custom
                    copy.isCustom = true
                    sheet = .builder(copy)
                }
            }
        }
    }

    private var newWorkoutCard: some View {
        Button { sheet = .builder(nil) } label: {
            VStack(spacing: 8) {
                Text("+").font(theme.numberFont(36)).foregroundStyle(theme.accent)
                HUDLabel(text: "New workout")
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .hudPanel(highlight: theme.stroke.opacity(0.4))
        }
        .buttonStyle(HoverPlainButtonStyle())
    }

    private var freeRideSummary: String {
        let route = Routes.named(routeID).name
        guard goalKind != .none else { return "Free ride · \(route) · no goal" }
        return "Free ride · \(route) · \(Int(goalValue)) \(goalKind.unit(settings.units))"
    }

    private func exitFullScreen() {
        if Platform.isFullScreen { Platform.toggleFullScreen() }
    }

    private func startBar(margin: CGFloat) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.stroke).frame(height: 1)
            startButton
                .padding(.horizontal, margin)
                .padding(.vertical, 16)
        }
        .background(theme.background)
    }

    private var startButton: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                startSummary.fixedSize()
                Spacer(minLength: 16)
                startActions
            }
            HStack(spacing: 12) {
                Spacer(minLength: 0)
                startActions
            }
        }
    }

    @ViewBuilder
    private var startSummary: some View {
            if mode == .free {
                Text(freeRideSummary).font(theme.labelFont(13)).foregroundStyle(theme.dim)
            } else if let w = selectedWorkout {
                Text("\(w.name) · \(Fmt.duration(w.duration)) · TSS \(w.plannedTSS)")
                    .font(theme.labelFont(13)).foregroundStyle(theme.dim)
            } else {
                Text("Pick a workout").font(theme.labelFont(13)).foregroundStyle(theme.dim)
            }
    }

    private var startActions: some View {
        HStack(spacing: 16) {
            if !trainer.isConnected {
                HUDLabel(text: "No trainer connected", color: theme.high)
            }
            Button(theme.label(mode == .workout ? "Start \(selectedWorkout?.name ?? "workout")" : "Start ride")) {
                onStart(RideConfig(
                    workout: mode == .workout ? selectedWorkout : nil,
                    route: mode == .workout ? Routes.flat : Routes.named(routeID),
                    // Distance goals are entered in display units; rides run in kilometres.
                    goal: RideGoal(kind: goalKind,
                                   value: goalKind == .distance ? settings.units.kilometres(goalValue) : goalValue)
                ))
            }
            .buttonStyle(HUDButtonStyle(prominent: true))
            .disabled(mode == .workout && selectedWorkout == nil)
            .keyboardShortcut(.return, modifiers: [])
        }
    }
}

/// Live watts that redraw on every trainer packet without re-rendering the home screen.
private struct LiveWatts: View {
    @ObservedObject var live: LiveMetrics
    @Environment(\.theme) private var theme

    var body: some View {
        Text("\(live.power)")
            .font(theme.numberFont(34))
            .foregroundStyle(theme.primary)
    }
}

/// Goal slider in the theme's ink: filled track up to the value and a solid knob.
/// Click or drag anywhere on it; values snap to `step`.
private struct GoalSlider: View {
    @Environment(\.theme) private var theme
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    private let knob: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width - knob)
            let f = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .leading) {
                Capsule().fill(theme.primary.opacity(0.12)).frame(height: 6)
                Capsule().fill(theme.primary).frame(width: knob / 2 + f * w, height: 6)
                Circle()
                    .fill(theme.primary)
                    .overlay(Circle().stroke(theme.background, lineWidth: 3))
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    .offset(x: f * w)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let f = min(1, max(0, (g.location.x - knob / 2) / w))
                let raw = range.lowerBound + Double(f) * (range.upperBound - range.lowerBound)
                value = min(range.upperBound, max(range.lowerBound, (raw / step).rounded() * step))
            })
        }
        .frame(height: 32)
        .pointingHandCursor()
    }
}
