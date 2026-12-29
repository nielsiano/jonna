import SwiftUI

/// Simple interval builder: warm-up, N × (work / recovery), cool-down.
/// Duplicated built-ins keep their exact steps unless the interval fields are changed.
struct WorkoutBuilderView: View {
    let editing: Workout?
    let onSave: (Workout) -> Void

    @EnvironmentObject private var store: WorkoutStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.theme) private var theme
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name = "My intervals"
    @State private var warmup = true
    @State private var cooldown = true
    @State private var reps = 5
    @State private var onSeconds = 180
    @State private var onLow = 105
    @State private var onHigh = 115
    @State private var offSeconds = 180
    @State private var offPercent = 50
    @State private var customSteps: [WorkoutStep]?   // steps from a duplicated workout, until edited
    @State private var newID = UUID().uuidString     // stable id for a new workout (save + select agree)

    init(editing: Workout?, onSave: @escaping (Workout) -> Void) {
        self.editing = editing
        self.onSave = onSave
        if let editing {
            _name = State(initialValue: editing.name)
            _customSteps = State(initialValue: editing.steps)
        }
    }

    private var steps: [WorkoutStep] {
        if let customSteps { return customSteps }
        var s: [WorkoutStep] = []
        if warmup { s += WorkoutLibrary.warmup }
        s += WorkoutLibrary.intervals(
            reps, on: onSeconds, Double(onLow) / 100, Double(max(onLow, onHigh)) / 100,
            off: offSeconds, offLow: Double(offPercent - 5) / 100, offHigh: Double(offPercent + 5) / 100
        )
        if cooldown { s += WorkoutLibrary.cooldown }
        return s
    }

    private var workout: Workout {
        Workout(
            id: editing?.id ?? newID,
            name: name.isEmpty ? "Custom workout" : name,
            category: .custom,
            summary: customSteps == nil
                ? "\(reps) × \(Fmt.clock(onSeconds)) at \(onLow)–\(onHigh)% with \(Fmt.clock(offSeconds)) easy"
                : editing?.summary ?? "",
            steps: steps,
            isCustom: true
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(editing == nil ? "New workout" : "Edit workout")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.primary)
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(SettingsButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.save(workout)
                    onSave(workout)
                    dismiss()
                }
                .buttonStyle(SettingsButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            Rectangle().fill(theme.stroke).frame(height: 1)

            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    sectionTitle("Name")
                    TextField("Workout name", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.primary)
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.primary.opacity(0.07)))
                }

                if customSteps != nil {
                    HStack {
                        Text("Using the steps of the original workout.").font(.system(size: 13)).foregroundStyle(theme.dim)
                        Spacer()
                        Button("Build intervals instead") { customSteps = nil }.buttonStyle(SettingsButtonStyle())
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        sectionTitle("Intervals")
                        SettingsRow(title: "Repeats", detail: "Number of work intervals", onTap: nil,
                                    control: ValueStepper(value: "\(reps) ×") { reps = max(1, reps - 1) } plus: { reps = min(30, reps + 1) })
                        SettingsRow(title: "Work", detail: "Length of each interval", onTap: nil,
                                    control: ValueStepper(value: Fmt.clock(onSeconds)) {
                                        onSeconds = max(10, onSeconds - (onSeconds <= 60 ? 10 : 30))
                                    } plus: {
                                        onSeconds = min(3600, onSeconds + (onSeconds < 60 ? 10 : 30))
                                    })
                        SettingsRow(title: "Work intensity", detail: "Target as % of FTP", onTap: nil,
                                    control: ValueStepper(value: "\(onLow)–\(onHigh)%") {
                                        onLow = max(30, onLow - 1); onHigh = max(onLow, onHigh - 1)
                                    } plus: {
                                        if onHigh < 200 { onLow += 1; onHigh += 1 }
                                    })
                        SettingsRow(title: "Target range", detail: "How wide the on-target band is", onTap: nil,
                                    control: ValueStepper(value: "±\((onHigh - onLow) / 2)%") {
                                        if onHigh - onLow >= 2 { onLow += 1; onHigh -= 1 }
                                    } plus: {
                                        if onLow > 30, onHigh < 200 { onLow -= 1; onHigh += 1 }
                                    })
                        SettingsRow(title: "Recovery", detail: "Easy spinning between intervals", onTap: nil,
                                    control: ValueStepper(value: Fmt.clock(offSeconds)) {
                                        offSeconds = max(10, offSeconds - (offSeconds <= 60 ? 10 : 30))
                                    } plus: {
                                        offSeconds = min(1800, offSeconds + (offSeconds < 60 ? 10 : 30))
                                    })
                        SettingsRow(title: "Recovery intensity", detail: "As % of FTP", onTap: nil,
                                    control: ValueStepper(value: "\(offPercent)%") {
                                        offPercent = max(30, offPercent - 5)
                                    } plus: {
                                        offPercent = min(80, offPercent + 5)
                                    })
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        sectionTitle("Warm-up & cool-down")
                        toggleRow("Warm up", detail: "13 min progressive, with a short opener", isOn: $warmup)
                        toggleRow("Cool down", detail: "10 min easy", isOn: $cooldown)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionTitle("Preview")
                        Spacer()
                        Text("\(Fmt.duration(workout.duration)) · TSS \(workout.plannedTSS) · peak \(Int(Double(settings.ftp) * (steps.map(\.high).max() ?? 0))) W")
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(theme.dim)
                    }
                    WorkoutProfile(workout: workout, zoneColors: true, ftp: settings.ftp)
                        .frame(height: 80)
                }
            }
            .padding(24)
        }
        .sheetContainer(width: 640)
        .background(theme.background)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.primary)
    }

    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        SettingsRow(title: title, detail: detail, onTap: { isOn.wrappedValue.toggle() },
                    control: Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        .tint(.green).allowsHitTesting(false))
    }
}
