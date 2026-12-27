import Foundation

struct Point: Equatable, Identifiable { var day: Tag; var value: Double; var id: Int { day.number } }

struct Record: Identifiable {
    var exerciseId: String
    var weight = 0.0, oneRm = 0.0, reps = 0, duration = 0
    var day: Tag
    var id: String { exerciseId }
}

struct NewRecord: Equatable, Hashable { var exerciseId: String; var metric: Metric; var value: Double }

enum Metric: String, CaseIterable {
    case oneRm, weight, volume, reps, duration
    var title: String {
        switch self {
        case .oneRm: "Geschätztes 1RM"
        case .weight: "Höchstes Gewicht"
        case .volume: "Volumen"
        case .reps: "Meiste Wiederholungen"
        case .duration: "Längste Haltezeit"
        }
    }
    func of(_ s: SetResult) -> Double {
        switch self {
        case .oneRm: oneRepMax(s.weight, s.reps)
        case .weight: s.weight
        case .volume: s.weight * Double(s.reps)
        case .reps: Double(s.reps)
        case .duration: Double(s.duration)
        }
    }
}

enum Statistik {
    static func working(_ s: Session) -> [SetResult] { s.sets.filter { $0.type != .warmup } }

    /// Sätze der letzten Einheit mit dieser Übung.
    static func lastSets(_ sessions: [Session], _ exerciseId: String) -> [SetResult] {
        sessions.filter { $0.sets.contains { $0.exerciseId == exerciseId } }.max { $0.startedAt < $1.startedAt }?.sets.filter { $0.exerciseId == exerciseId } ?? []
    }

    static func series(_ sessions: [Session], _ exerciseId: String, _ metric: Metric, from: Tag, to: Tag) -> [Point] {
        var days: [Tag: Double] = [:]
        for s in sessions where s.day >= from && s.day <= to {
            for x in working(s) where x.exerciseId == exerciseId {
                let v = metric.of(x)
                days[s.day] = metric == .volume ? days[s.day, default: 0] + v : max(days[s.day, default: 0], v)
            }
        }
        return days.filter { $0.value > 0 }.map { Point(day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }

    enum Total { case count, minutes, volume, distance }

    /// Summen je Woche, auch leere Wochen.
    static func weekly(_ sessions: [Session], _ total: Total, weeks: Int, today: Tag = .today) -> [Point] {
        var sums: [Tag: Double] = [:]
        for s in sessions {
            let v: Double = switch total {
            case .count: 1
            case .minutes: Double(s.duration) / 60
            case .volume: s.volume
            case .distance: s.distance
            }
            sums[s.day.monday, default: 0] += v
        }
        return (0..<weeks).reversed().map { let d = today.monday + -7 * $0; return Point(day: d, value: sums[d] ?? 0) }
    }

    /// Gewertete Sätze je Muskelgruppe. Nebenmuskeln zählen halb.
    static func muscleSets(_ sessions: [Session], from: Tag, exercise: (String) -> Exercise?) -> [String: Double] {
        var result: [String: Double] = [:]
        for s in sessions where s.day >= from {
            for x in working(s) {
                guard let e = exercise(x.exerciseId) else { continue }
                result[e.muscle, default: 0] += 1
                for m in e.secondaryMuscles { result[m, default: 0] += 0.5 }
            }
        }
        return result
    }

    static func records(_ sessions: [Session]) -> [Record] {
        var best: [String: Record] = [:]
        for s in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            for x in working(s) {
                var r = best[x.exerciseId] ?? Record(exerciseId: x.exerciseId, day: s.day)
                let old = r
                r.weight = max(r.weight, x.weight)
                r.oneRm = max(r.oneRm, oneRepMax(x.weight, x.reps))
                r.reps = max(r.reps, x.reps)
                r.duration = max(r.duration, x.duration)
                if r.weight > old.weight || r.oneRm > old.oneRm || r.reps > old.reps || r.duration > old.duration { r.day = s.day }
                best[x.exerciseId] = r
            }
        }
        return best.values.sorted { ($1.day, $0.exerciseId) < ($0.day, $1.exerciseId) }
    }

    /// Welche Bestwerte diese Einheit gegenüber allen früheren verbessert hat. Die erste Einheit zählt nicht.
    static func newRecords(_ session: Session, _ sessions: [Session]) -> [NewRecord] {
        var seen: [String] = []
        for x in working(session) where !seen.contains(x.exerciseId) { seen.append(x.exerciseId) }
        return seen.flatMap { id -> [NewRecord] in
            let now = working(session).filter { $0.exerciseId == id }
            let before = sessions.filter { $0.id != session.id && $0.startedAt <= session.startedAt }.flatMap(working).filter { $0.exerciseId == id }
            guard !before.isEmpty else { return [] }
            func top(_ sets: [SetResult], _ m: Metric) -> Double { sets.map(m.of).max() ?? 0 }
            let metrics: [Metric] = top(now, .weight) > 0 ? [.weight, .oneRm, .duration] : [.reps, .duration]
            return metrics.filter { top(now, $0) > top(before, $0) + 1e-6 }.map { NewRecord(exerciseId: id, metric: $0, value: top(now, $0)) }
        }
    }

    /// Wochen in Folge mit Training. Die laufende Woche zählt mit, bricht die Serie aber nicht.
    static func streak(_ sessions: [Session], today: Tag = .today) -> Int {
        let weeks = Set(sessions.map(\.day.monday))
        var week = today.monday, count = weeks.contains(week) ? 1 : 0
        week = week + -7
        while weeks.contains(week) { count += 1; week = week + -7 }
        return count
    }
}
