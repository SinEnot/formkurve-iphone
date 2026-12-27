import Foundation

struct FormkurveError: LocalizedError {
    var text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

enum JSON {
    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = [.sortedKeys]
        return e
    }
    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }
}

/// Alles, was gespeichert wird, außer dem laufenden Training.
struct Library: Codable, Equatable {
    var version = 1
    var exercises: [Exercise] = []    // eigene Übungen und ausgeblendete mitgelieferte
    var workouts: [Workout] = []
    var sessions: [Session] = []
    var schedule: [ScheduleEntry] = []
    var weights: [WeightEntry] = []
    var settings = Settings()
}

/// Dateien auf dem iPhone. Es wird immer erst die neue Datei fertig geschrieben, dann ersetzt.
/// Der letzte gute Stand bleibt zusätzlich als Kopie erhalten.
struct Storage {
    let folder: URL
    var file: URL { folder.appendingPathComponent("formkurve.json") }
    var copy: URL { folder.appendingPathComponent("formkurve-kopie.json") }
    var active: URL { folder.appendingPathComponent("training.json") }

    init(_ folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    enum Loaded { case fresh, normal(Library), rescued(Library), unreadable(URL) }

    func load() -> Loaded {
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) || fm.fileExists(atPath: copy.path) else { return .fresh }
        if let library = read(file) { return .normal(library) }
        // Die beschädigte Datei wird nie gelöscht, sondern beiseitegelegt.
        let aside = folder.appendingPathComponent("beschaedigt-\(localStamp().replacingOccurrences(of: ":", with: "")).json")
        if fm.fileExists(atPath: file.path) { try? fm.moveItem(at: file, to: aside) }
        if let library = read(copy) { return .rescued(library) }
        return .unreadable(aside)
    }

    private func read(_ url: URL) -> Library? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSON.decoder.decode(Library.self, from: data)
    }

    func save(_ library: Library) throws {
        let data = try JSON.encoder.encode(library)
        if let old = try? Data(contentsOf: file), !old.isEmpty, old != data, (try? JSON.decoder.decode(Library.self, from: old)) != nil {
            try? old.write(to: copy, options: .atomic)
        }
        try data.write(to: file, options: .atomic)
    }

    func saveActive(_ live: LiveTraining?) throws {
        guard var live else {
            if FileManager.default.fileExists(atPath: active.path) { try FileManager.default.removeItem(at: active) }
            return
        }
        live.savedAt = Date()
        try JSON.encoder.encode(live).write(to: active, options: .atomic)
    }

    func loadActive(_ now: Date = Date()) -> LiveTraining? {
        guard let data = try? Data(contentsOf: active), var live = try? JSON.decoder.decode(LiveTraining.self, from: data), live.isConsistent else { return nil }
        live.restored(now)
        return live
    }
}
