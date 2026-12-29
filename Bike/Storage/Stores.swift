import Foundation

enum AppFiles {
    static let root: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Bike", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static let rides: URL = {
        let url = root.appendingPathComponent("Rides", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static let customWorkouts = root.appendingPathComponent("workouts.json")
}

/// Custom workouts the user has built, stored as one JSON file.
final class WorkoutStore: ObservableObject {
    @Published private(set) var custom: [Workout] = []

    var all: [Workout] { WorkoutLibrary.builtIn + custom }

    init() {
        guard let data = try? Data(contentsOf: AppFiles.customWorkouts) else { return }
        if let list = try? JSONDecoder().decode([Workout].self, from: data) {
            custom = list
        } else {
            // Unreadable file: move it aside rather than overwrite it on the next save.
            let backup = AppFiles.customWorkouts.deletingPathExtension()
                .appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: AppFiles.customWorkouts, to: backup)
        }
    }

    func save(_ workout: Workout) {
        if let i = custom.firstIndex(where: { $0.id == workout.id }) {
            custom[i] = workout
        } else {
            custom.append(workout)
        }
        persist()
    }

    func delete(_ workout: Workout) {
        custom.removeAll { $0.id == workout.id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(custom) {
            try? data.write(to: AppFiles.customWorkouts, options: .atomic)
        }
    }
}

/// Finished rides, one JSON file each in ~/Library/Application Support/Bike/Rides.
final class RideStore: ObservableObject {
    @Published private(set) var rides: [RideRecord] = []

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() { reload() }

    #if DEBUG
    /// In-memory store for snapshots — never reads or writes the real rides folder.
    init(preview rides: [RideRecord]) { self.rides = rides }
    #endif

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: AppFiles.rides, includingPropertiesForKeys: nil)) ?? []
        rides = files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(RideRecord.self, from: Data(contentsOf: $0)) }
            .sorted { $0.start > $1.start }
    }

    func save(_ ride: RideRecord) {
        guard let data = try? encoder.encode(ride) else { return }
        try? data.write(to: url(for: ride), options: .atomic)
        rides.removeAll { $0.id == ride.id }
        rides.insert(ride, at: 0)
    }

    func delete(_ ride: RideRecord) {
        try? FileManager.default.removeItem(at: url(for: ride))
        rides.removeAll { $0.id == ride.id }
    }

    private func url(for ride: RideRecord) -> URL {
        AppFiles.rides.appendingPathComponent("\(ride.id.uuidString).json")
    }
}
