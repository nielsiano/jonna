#if DEBUG && os(macOS)
import AppKit
import SwiftUI

/// `Bike.app/Contents/MacOS/Bike -snapshots <dir>` renders key screens to PNG and quits.
/// Lets layouts be checked without screen-recording access.
enum Snapshots {
    @MainActor
    static func runIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-snapshots"), i + 1 < args.count else { return }
        let dir = URL(fileURLWithPath: args[i + 1])
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Cue.muted = true

        // Sandboxed settings and an empty ride store: snapshots never touch the user's own data.
        let sandbox = UserDefaults(suiteName: "jonna.snapshots")!
        sandbox.removePersistentDomain(forName: "jonna.snapshots")
        let settings = AppSettings(defaults: sandbox)
        let trainer = TrainerManager()
        trainer.connectDemo()
        let workouts = WorkoutStore()
        let rides = RideStore(preview: [])

        for base in Themes.all {
          for dark in [true, false] {
            let theme = Themes.named(base.id, dark: dark)
            let prefix = dark ? theme.id : "\(theme.id)-light"
            settings.themeID = theme.id
            func render<V: View>(_ name: String, _ size: CGSize, _ view: V) {
                let root = view
                    .environmentObject(settings).environmentObject(trainer)
                    .environmentObject(workouts).environmentObject(rides)
                    .environment(\.theme, theme).environment(\.isSnapshot, true)
                    .defaultAppStorage(sandbox)   // @AppStorage (tabs, goals) never touches the user's own
                    .frame(width: size.width, height: size.height)
                    .preferredColorScheme(dark ? .dark : .light)
                    .environment(\.colorScheme, dark ? .dark : .light)
                let r = ImageRenderer(content: root)
                r.scale = 1
                guard let img = r.nsImage, let tiff = img.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
                try? png.write(to: dir.appendingPathComponent("\(prefix)-\(name).png"))
            }

            let vo2 = WorkoutLibrary.builtIn.first { $0.id == "vo2-5x3" }!
            let workoutRide = RideConfig(workout: vo2, route: Routes.flat, goal: RideGoal(kind: .none, value: 0))
            let s1 = RideSession(workout: vo2, route: Routes.flat, goal: workoutRide.goal, settings: settings, trainer: trainer)
            s1.start()
            s1.debugFastForward(seconds: 16 * 60 + 40)
            s1.lap()
            s1.debugFastForward(seconds: 45)
            render("ride-workout", CGSize(width: 1440, height: 900), RideView(session: s1) { _ in })
            _ = s1.finish()

            let s0 = RideSession(workout: vo2, route: Routes.flat, goal: workoutRide.goal, settings: settings, trainer: trainer)
            render("ride-ready", CGSize(width: 1440, height: 900), RideView(session: s0) { _ in })
            _ = s0.finish()

            let s3 = RideSession(workout: vo2, route: Routes.flat, goal: workoutRide.goal, settings: settings, trainer: trainer)
            s3.start()
            s3.debugFastForward(seconds: 13 * 60 - 7)   // 7 s before the first interval
            render("ride-countdown", CGSize(width: 1440, height: 900), RideView(session: s3) { _ in })
            _ = s3.finish()

            let s2 = RideSession(workout: nil, route: Routes.mountain, goal: RideGoal(kind: .distance, value: 40),
                                 settings: settings, trainer: trainer)
            s2.start()
            s2.debugFastForward(seconds: 12 * 60)
            s2.lap()
            s2.debugFastForward(seconds: 13 * 60)
            render("ride-mountain", CGSize(width: 1440, height: 900), RideView(session: s2) { _ in })
            render("ride-narrow", CGSize(width: 820, height: 1000), RideView(session: s2) { _ in })

            render("home", CGSize(width: 1728, height: 1117), HomeView { _ in })
            for tab in SettingsView.Tab.allCases {
                sandbox.set(tab.rawValue, forKey: "settingsTab")
                render(tab == .general ? "settings" : "settings-\(tab.rawValue.lowercased())",
                       CGSize(width: 600, height: tab == .zones ? 1220 : 760), SettingsView())
            }
            render("trainer", CGSize(width: 560, height: 600), TrainerSheet())
            render("builder", CGSize(width: 640, height: 900), WorkoutBuilderView(editing: nil) { _ in })
            if let record = s2.finish() {
                render("summary", CGSize(width: 1280, height: 1250), RideSummaryView(ride: record))
                try? RideSummaryContent.png(for: record, settings: settings, theme: theme, units: settings.units,
                                            colorScheme: dark ? .dark : .light)?
                    .write(to: dir.appendingPathComponent("\(prefix)-summary-image.png"))
                render("history-empty", CGSize(width: 1100, height: 720),
                       HistoryView().environmentObject(RideStore(preview: [])))
                render("history", CGSize(width: 1100, height: 720),
                       HistoryView().environmentObject(RideStore(preview: [record, { var r = record; r.id = UUID(); return r }()])))
                try? TCXExporter.tcx(for: record).write(to: dir.appendingPathComponent("\(prefix)-ride.tcx"), atomically: true, encoding: .utf8)
                try? FITExporter.fit(for: record).write(to: dir.appendingPathComponent("\(prefix)-ride.fit"))
            }
          }
        }
        exit(0)
    }
}
#endif
