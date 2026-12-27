import Foundation

/// Datei zum Abgleich zwischen iPhone und Windows. Beim Einlesen wird nur ergänzt, nie gelöscht.
struct Exchange: Codable {
    var app = "Formkurve"
    var type = "exchange"
    var version = 1
    var created: String
    var exercises: [Exercise]
    var workouts: [Workout]
    var sessions: [Session]
    var bodyWeight: [WeightEntry]
}

struct MergeResult: Equatable {
    var sessions = 0, workouts = 0, updated = 0, exercises = 0, weights = 0
    var text: String {
        var parts: [String] = []
        if sessions > 0 { parts.append(sessions == 1 ? "1 Training" : "\(sessions) Trainings") }
        if workouts > 0 { parts.append(workouts == 1 ? "1 neues Workout" : "\(workouts) neue Workouts") }
        if updated > 0 { parts.append(updated == 1 ? "1 geändertes Workout" : "\(updated) geänderte Workouts") }
        if exercises > 0 { parts.append(exercises == 1 ? "1 eigene Übung" : "\(exercises) eigene Übungen") }
        if weights > 0 { parts.append(weights == 1 ? "1 Gewichtseintrag" : "\(weights) Gewichtseinträge") }
        return parts.isEmpty ? "Alles war schon auf dem gleichen Stand." : "Übernommen: " + parts.joined(separator: ", ") + "."
    }
}

extension Exchange {
    init(_ library: Library, _ inhalt: Inhalt) {
        created = localStamp()
        // Unveränderte mitgelieferte Vorlagen hat die andere Seite schon.
        workouts = library.workouts.filter { w in
            guard let key = w.key, let original = inhalt.workouts.first(where: { $0.key == key }) else { return true }
            return !w.sameContent(as: original)
        }
        sessions = library.sessions
        bodyWeight = library.weights
        let used = Set(workouts.flatMap { $0.items.flatMap { [$0.exerciseId] + $0.alternatives } } + sessions.flatMap { $0.sets.map(\.exerciseId) })
        exercises = inhalt.exercises.filter { used.contains($0.id) } + library.exercises.filter { $0.key == nil && (used.contains($0.id) || !$0.archived) }
    }

    static func read(_ data: Data) throws -> Exchange {
        struct Head: Decodable { var app: String?; var type: String?; var version: Int? }
        guard let head = try? JSON.decoder.decode(Head.self, from: data), head.app == "Formkurve" else {
            throw FormkurveError("Diese Datei stammt nicht aus Formkurve.")
        }
        guard head.type == "exchange" else {
            throw FormkurveError("Das ist keine Austauschdatei. Nimm am PC im Profil den Knopf „Für iPhone speichern“.")
        }
        guard head.version == 1 else { throw FormkurveError("Die Datei stammt aus einer neueren Version von Formkurve.") }
        do { return try JSON.decoder.decode(Exchange.self, from: data) } catch { throw FormkurveError("Die Datei ist beschädigt. Es wurde nichts geändert.") }
    }

    func merge(into library: inout Library, _ inhalt: Inhalt) throws -> MergeResult {
        var new = library, result = MergeResult()
        var ids: [String: String] = [:]
        for e in exercises {
            if let key = e.key, inhalt.exercises.contains(where: { $0.key == key }) {
                ids[e.id] = key
            } else if let own = new.exercises.first(where: { $0.key == nil && $0.name == e.name && $0.muscle == e.muscle }) {
                ids[e.id] = own.id
            } else {
                var copy = e
                copy.id = UUID().uuidString
                copy.key = nil
                copy.archived = false
                new.exercises.append(copy)
                ids[e.id] = copy.id
                result.exercises += 1
            }
        }
        func mapped(_ id: String) throws -> String {
            guard let own = ids[id] else { throw FormkurveError("In der Datei fehlt eine Übung. Es wurde nichts geändert.") }
            return own
        }
        for w in workouts {
            var w = w
            for n in w.items.indices {
                w.items[n].exerciseId = try mapped(w.items[n].exerciseId)
                w.items[n].alternatives = w.items[n].alternatives.compactMap { ids[$0] }
            }
            let at = new.workouts.firstIndex { w.key != nil ? $0.key == w.key : $0.key == nil && $0.name == w.name && $0.kind == w.kind }
            if let at {
                if !new.workouts[at].sameContent(as: w) && w.updatedAt > new.workouts[at].updatedAt {
                    w.id = new.workouts[at].id
                    new.workouts[at] = w
                    result.updated += 1
                }
            } else {
                w.id = UUID().uuidString
                w.key = nil
                new.workouts.append(w)
                result.workouts += 1
            }
        }
        var known = Set(new.sessions.map { $0.startedAt + "|" + $0.name })
        for s in sessions where known.insert(s.startedAt + "|" + s.name).inserted {
            var s = s
            s.id = UUID().uuidString
            s.workoutId = nil
            for n in s.sets.indices { s.sets[n].exerciseId = try mapped(s.sets[n].exerciseId) }
            new.sessions.append(s)
            result.sessions += 1
        }
        new.sessions.sort { $0.startedAt < $1.startedAt }
        let days = Set(new.weights.map(\.date))
        for w in bodyWeight where !days.contains(w.date) && w.kg > 0 && Tag(w.date) != nil {
            new.weights.append(w)
            result.weights += 1
        }
        new.weights.sort { $0.date < $1.date }
        library = new
        return result
    }
}
