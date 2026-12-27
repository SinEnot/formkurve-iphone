import Foundation

// Datenmodelle. Die Namen in den Dateien (exercise_id, is_template …) sind dieselben wie in Formkurve für Windows.

extension KeyedDecodingContainer {
    /// Fehlende Angaben bekommen den Standardwert, falsche Angaben sind ein Fehler.
    func value<T: Decodable>(_ key: Key, _ fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

func clamp<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T { min(max(value, low), high) }

enum SetKind: String, Codable, CaseIterable {
    case warmup, work, drop
    var title: String { ["warmup": "Aufwärmen", "work": "Arbeitssatz", "drop": "Dropsatz"][rawValue]! }
    var short: String { ["warmup": "W", "work": "", "drop": "D"][rawValue]! }
}

struct SetSpec: Codable, Equatable {
    var type = SetKind.work
    var reps = 10
    var weight = 0.0
    var rest = 90
    var rpe: Double?
    var rir: Int?
    var tempo = ""
    var hold = 0
    var duration = 0

    init(type: SetKind = .work, reps: Int = 10, weight: Double = 0, rest: Int = 90, rpe: Double? = nil, rir: Int? = nil, tempo: String = "", hold: Int = 0, duration: Int = 0) {
        (self.type, self.reps, self.weight, self.rest, self.rpe) = (type, reps, weight, rest, rpe)
        (self.rir, self.tempo, self.hold, self.duration) = (rir, tempo, hold, duration)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = SetKind(rawValue: try c.value(.type, "work")) ?? .work
        reps = clamp(try c.value(.reps, 10), 0, 999)
        weight = clamp(try c.value(.weight, 0), 0, 2000)
        rest = clamp(try c.value(.rest, 90), 0, 3600)
        rpe = try c.decodeIfPresent(Double.self, forKey: .rpe).map { clamp($0, 1, 10) }
        rir = try c.decodeIfPresent(Int.self, forKey: .rir).map { clamp($0, 0, 20) }
        tempo = String(try c.value(.tempo, "").prefix(20))
        hold = clamp(try c.value(.hold, 0), 0, 3600)
        duration = clamp(try c.value(.duration, 0), 0, 36000)
    }
}

enum ProgressionKind: String, Codable, CaseIterable {
    case none, linear, double, reps
    var title: String {
        switch self {
        case .none: "Keine"
        case .linear: "Mehr Gewicht"
        case .double: "Erst Wiederholungen, dann Gewicht"
        case .reps: "Mehr Wiederholungen"
        }
    }
    var explanation: String {
        switch self {
        case .none: "Die Vorgaben bleiben, wie du sie einträgst."
        case .linear: "Hast du alle Sätze geschafft, steigt das Gewicht um den Schritt."
        case .double: "Du steigerst die Wiederholungen bis zum oberen Wert. Dann steigt das Gewicht und es geht unten weiter."
        case .reps: "Hast du alle Sätze geschafft, kommen Wiederholungen oder Sekunden dazu."
        }
    }
}

struct Progression: Codable, Equatable {
    var type = ProgressionKind.none
    var step = 2.5
    var min = 8
    var max = 12

    init(type: ProgressionKind = .none, step: Double = 2.5, min: Int = 8, max: Int = 12) {
        (self.type, self.step, self.min, self.max) = (type, step, min, max)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = ProgressionKind(rawValue: try c.value(.type, "none")) ?? .none
        step = clamp(try c.value(.step, 2.5), 0, 100)
        min = clamp(try c.value(.min, 8), 1, 999)
        max = Swift.max(min, clamp(try c.value(.max, 12), 1, 999))
    }
}

struct Item: Codable, Equatable, Identifiable {
    var uid = UUID()                 // nur für die Anzeige, wird nicht gespeichert
    var exerciseId: String
    var sets: [SetSpec] = []
    var unit = "kg"
    var groupId = 0
    var groupType = ""
    var goal = ""
    var notes = ""
    var alternatives: [String] = []
    var progression = Progression()
    var id: UUID { uid }

    enum CodingKeys: String, CodingKey { case exerciseId, sets, unit, groupId, groupType, goal, notes, alternatives, progression }

    init(_ exerciseId: String, _ sets: [SetSpec] = [], unit: String = "kg", groupId: Int = 0) {
        (self.exerciseId, self.sets, self.unit, self.groupId) = (exerciseId, sets, unit, groupId)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        sets = try c.value(.sets, [])
        unit = try c.value(.unit, "kg") == "lb" ? "lb" : "kg"
        groupId = try c.value(.groupId, 0)
        groupType = try c.value(.groupType, "")
        goal = try c.value(.goal, "")
        notes = try c.value(.notes, "")
        alternatives = try c.value(.alternatives, [])
        progression = try c.value(.progression, Progression())
    }

    static func == (a: Item, b: Item) -> Bool {
        a.exerciseId == b.exerciseId && a.sets == b.sets && a.unit == b.unit && a.groupId == b.groupId && a.groupType == b.groupType
            && a.goal == b.goal && a.notes == b.notes && a.alternatives == b.alternatives && a.progression == b.progression
    }

    var groupTitle: String { ["superset": "Supersatz", "triset": "Tri-Satz", "circuit": "Zirkel"][groupType] ?? "" }
}

enum SegmentKind: String, Codable, CaseIterable {
    case warmup, steady, work, rest, cooldown
    var title: String { ["warmup": "Aufwärmen", "steady": "Gleichmäßig", "work": "Belastung", "rest": "Erholung", "cooldown": "Cooldown"][rawValue]! }
}

struct Segment: Codable, Equatable, Identifiable {
    var uid = UUID()
    var kind = SegmentKind.steady
    var duration = 600
    var distance = 0.0
    var speed = 0.0
    var incline = 0.0
    var resistance = 0
    var heartRate = 0
    var zone = 0
    var id: UUID { uid }

    enum CodingKeys: String, CodingKey { case kind, duration, distance, speed, incline, resistance, heartRate, zone }

    init(_ kind: SegmentKind = .steady, _ duration: Int = 600, distance: Double = 0, speed: Double = 0, zone: Int = 0) {
        (self.kind, self.duration, self.distance, self.speed, self.zone) = (kind, duration, distance, speed, zone)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = SegmentKind(rawValue: try c.value(.kind, "steady")) ?? .steady
        duration = clamp(try c.value(.duration, 0), 0, 86400)
        distance = clamp(try c.value(.distance, 0), 0, 1000)
        speed = clamp(try c.value(.speed, 0), 0, 100)
        incline = clamp(try c.value(.incline, 0), 0, 50)
        resistance = clamp(try c.value(.resistance, 0), 0, 100)
        heartRate = clamp(try c.value(.heartRate, 0), 0, 250)
        zone = clamp(try c.value(.zone, 0), 0, 5)
    }

    static func == (a: Segment, b: Segment) -> Bool {
        a.kind == b.kind && a.duration == b.duration && a.distance == b.distance && a.speed == b.speed && a.incline == b.incline
            && a.resistance == b.resistance && a.heartRate == b.heartRate && a.zone == b.zone
    }
}

struct Workout: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var key: String?                  // nur bei mitgelieferten Vorlagen
    var name: String
    var kind = "strength"
    var activity = ""
    var category = "other"
    var goal = "fitness"
    var level = 1
    var location = "gym"
    var description = ""
    var notes = ""
    var targetMinutes = 0
    var isTemplate = false
    var updatedAt = ""
    var items: [Item] = []
    var segments: [Segment] = []

    var isCardio: Bool { kind == "cardio" }
    var isEmpty: Bool { isCardio ? segments.isEmpty : !items.contains { !$0.sets.isEmpty } }

    init(name: String, kind: String = "strength", items: [Item] = [], segments: [Segment] = []) {
        (self.name, self.kind, self.items, self.segments) = (name, kind, items, segments)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, UUID().uuidString)
        key = try c.decodeIfPresent(String.self, forKey: .key)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.value(.kind, "strength")
        activity = try c.value(.activity, "")
        category = try c.value(.category, "other")
        goal = try c.value(.goal, "fitness")
        level = clamp(try c.value(.level, 1), 1, 3)
        location = try c.value(.location, "gym")
        description = try c.value(.description, "")
        notes = try c.value(.notes, "")
        targetMinutes = clamp(try c.value(.targetMinutes, 0), 0, 600)
        isTemplate = try c.value(.isTemplate, false)
        updatedAt = try c.value(.updatedAt, "")
        items = try c.value(.items, [])
        segments = try c.value(.segments, [])
        guard ["strength", "cardio"].contains(kind), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "Name oder Art fehlt")
        }
        normalizeGroups(&items)
    }

    /// Gleicher Inhalt, unabhängig von Kennung und Änderungszeit.
    func sameContent(as other: Workout) -> Bool {
        var a = self, b = other
        a.id = ""; b.id = ""; a.updatedAt = ""; b.updatedAt = ""; a.key = nil; b.key = nil
        return a == b
    }
}

struct Exercise: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var key: String?
    var name: String
    var description = ""
    var mistakes = ""
    var muscle = "chest"
    var secondary = ""
    var equipment = "bodyweight"
    var level = 1
    var pattern = ""
    var timed = false
    var archived = false

    init(name: String) { self.name = name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, UUID().uuidString)
        key = try c.decodeIfPresent(String.self, forKey: .key)
        name = try c.decode(String.self, forKey: .name)
        description = try c.value(.description, "")
        mistakes = try c.value(.mistakes, "")
        muscle = try c.value(.muscle, "chest")
        secondary = try c.value(.secondary, "")
        equipment = try c.value(.equipment, "bodyweight")
        level = clamp(try c.value(.level, 1), 1, 3)
        pattern = try c.value(.pattern, "")
        timed = try c.value(.timed, false)
        archived = try c.value(.archived, false)
        guard Katalog.muscles[muscle] != nil, Katalog.equipment[equipment] != nil, !name.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .muscle, in: c, debugDescription: "Unbekannte Muskelgruppe oder Gerät")
        }
    }

    var secondaryMuscles: [String] { secondary.split(separator: ",").map(String.init) }
    var mistakeList: [String] { mistakes.split(separator: "\n").map(String.init) }
}

/// Ein erledigter Satz.
struct SetResult: Codable, Equatable {
    var exerciseId: String
    var itemPosition = 0
    var position = 0
    var type = SetKind.work
    var reps = 0
    var weight = 0.0
    var duration = 0
    var rpe: Double?
    var rir: Int?
}

/// Ein abgeschlossenes Training. Zeiten sind Ortszeit als Text: 2026-12-27T18:30:00
struct Session: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var workoutId: String?
    var name: String
    var kind = "strength"
    var activity = ""
    var startedAt: String
    var duration = 0
    var distance = 0.0
    var heartRate = 0
    var notes = ""
    var sets: [SetResult] = []

    init(name: String, kind: String = "strength", startedAt: String) {
        (self.name, self.kind, self.startedAt) = (name, kind, startedAt)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, UUID().uuidString)
        workoutId = try c.decodeIfPresent(String.self, forKey: .workoutId)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.value(.kind, "strength")
        activity = try c.value(.activity, "")
        startedAt = try c.decode(String.self, forKey: .startedAt)
        duration = Swift.max(0, try c.value(.duration, 0))
        distance = Swift.max(0, try c.value(.distance, 0))
        heartRate = Swift.max(0, try c.value(.heartRate, 0))
        notes = try c.value(.notes, "")
        sets = try c.value(.sets, [])
        guard Tag(String(startedAt.prefix(10))) != nil else {
            throw DecodingError.dataCorruptedError(forKey: .startedAt, in: c, debugDescription: "Ungültiges Datum")
        }
    }

    var isCardio: Bool { kind == "cardio" }
    var day: Tag { Tag(String(startedAt.prefix(10)))! }
    var volume: Double { sets.filter { $0.type != .warmup }.reduce(0) { $0 + $1.weight * Double($1.reps) } }
}

struct ScheduleEntry: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var date: String
    var workoutId: String?            // leer = Ruhetag
    var loadPercent = 100
    var status = "planned"            // planned, done, skipped
    var series = ""
}

struct WeightEntry: Codable, Equatable, Identifiable {
    var date: String
    var kg: Double
    var id: String { date }
}

struct PlanDay: Codable, Equatable { var weekday: Int; var workout: String }

struct Plan: Codable, Equatable, Identifiable {
    var name: String
    var goal: String
    var weeks: Int
    var deloadEvery: Int
    var days: [PlanDay]
    var id: String { name }
}

struct Pose: Codable { var id: String; var props: String; var anchor: String; var a: [Double]; var b: [Double]; var second: [[Double]] }
struct BodyPart: Codable { var muscle: String; var back: Bool; var parts: [[Double]] }

/// Mitgelieferte Übungen, Vorlagen, Pläne und Zeichnungen.
struct Inhalt: Codable {
    var exercises: [Exercise]
    var workouts: [Workout]
    var plans: [Plan]
    var poses: [Pose]
    var body: [BodyPart]
}

struct Settings: Codable, Equatable {
    var name = ""
    var unit = "kg"
    var sound = true
    var restNotification = true
    var weeklyGoal = 3
    var appearance = "system"         // system, dark, light

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.value(.name, "")
        unit = try c.value(.unit, "kg") == "lb" ? "lb" : "kg"
        sound = try c.value(.sound, true)
        restNotification = try c.value(.restNotification, true)
        weeklyGoal = clamp(try c.value(.weeklyGoal, 3), 1, 7)
        appearance = try c.value(.appearance, "system")
    }
}

/// Bezeichnungen in fester Reihenfolge.
struct Liste {
    let entries: [(key: String, title: String)]
    init(_ entries: [(String, String)]) { self.entries = entries.map { (key: $0.0, title: $0.1) } }
    subscript(_ key: String) -> String? { entries.first { $0.key == key }?.title }
    var keys: [String] { entries.map(\.key) }
}

enum Katalog {
    static let muscles = Liste([("chest", "Brust"), ("back", "Rücken"), ("shoulders", "Schultern"), ("biceps", "Bizeps"), ("triceps", "Trizeps"), ("forearms", "Unterarme"),
                                ("core", "Bauch und Core"), ("quads", "Quadrizeps"), ("hamstrings", "Beinbeuger"), ("glutes", "Gesäß"), ("calves", "Waden"), ("neck", "Nacken")])
    static let equipment = Liste([("barbell", "Langhantel"), ("dumbbell", "Kurzhantel"), ("kettlebell", "Kettlebell"), ("machine", "Gerät"), ("cable", "Kabelzug"),
                                  ("bodyweight", "Körpergewicht"), ("bar", "Klimmzugstange"), ("band", "Widerstandsband")])
    static let levels = Liste([("1", "Anfänger"), ("2", "Fortgeschritten"), ("3", "Erfahren")])
    static let goals = Liste([("muscle", "Muskelaufbau"), ("strength", "Kraftaufbau"), ("endurance", "Kraftausdauer"), ("fitness", "Allgemeine Fitness"), ("cardio", "Ausdauer")])
    static let categories = Liste([("single", "Einzelne Muskelgruppe"), ("full", "Ganzkörper"), ("upper", "Oberkörper"), ("lower", "Unterkörper"), ("push", "Push"), ("pull", "Pull"),
                                   ("legs", "Legs"), ("base", "Grundlagenausdauer"), ("interval", "Intervalle"), ("tempo", "Tempo"), ("other", "Sonstiges")])
    static let locations = Liste([("gym", "Fitnessstudio"), ("home", "Zu Hause"), ("anywhere", "Überall ohne Geräte")])
    static let activities = Liste([("run", "Laufen"), ("jog", "Joggen"), ("walk", "Gehen"), ("bike", "Radfahren"), ("ergometer", "Ergometer"), ("row", "Rudern"), ("swim", "Schwimmen"),
                                   ("elliptical", "Crosstrainer"), ("stairs", "Treppensteigen"), ("rope", "Seilspringen"), ("hiit", "HIIT"), ("interval", "Intervalltraining"),
                                   ("custom", "Eigenes Ausdauertraining")])
}
