import SwiftUI

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif

@main
struct BikeApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
    @StateObject private var settings = AppSettings()
    @StateObject private var trainer = TrainerManager()
    @StateObject private var workouts = WorkoutStore()
    @StateObject private var rides = RideStore()

    init() {
        #if DEBUG && os(macOS)
        Snapshots.runIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(trainer)
                .environmentObject(workouts)
                .environmentObject(rides)
                .preferredColorScheme(settings.colorScheme)
                .focusEffectDisabled()   // no system focus rings on HUD buttons
                .onAppear { trainer.live.smoothing = settings.powerSmoothing }
                .onChange(of: settings.powerSmoothing) { _, v in trainer.live.smoothing = v }
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 560)
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        #endif
    }
}

struct RideConfig: Identifiable {
    let id = UUID()
    var workout: Workout?
    var route: Route
    var goal: RideGoal
}

/// Switches between home, the live HUD and the post-ride summary.
struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var rides: RideStore
    @EnvironmentObject private var trainer: TrainerManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var activeRide: RideConfig?
    @State private var finishedRide: RideRecord?

    var body: some View {
        Group {
            if let activeRide {
                RideView(config: activeRide, settings: settings, trainer: trainer) { record in
                    if let record {
                        rides.save(record)
                        finishedRide = record
                    }
                    self.activeRide = nil
                }
                .id(activeRide.id)
            } else if let finishedRide {
                RideSummaryView(ride: finishedRide) { self.finishedRide = nil }
            } else {
                HomeView { activeRide = $0 }
            }
        }
        .environment(\.theme, settings.theme(for: colorScheme))
        .environment(\.units, settings.units)
    }
}
