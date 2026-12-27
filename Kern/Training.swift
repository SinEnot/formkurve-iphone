import Foundation

// Trainingslogik, gleich gerechnet wie in Formkurve für Windows.

func roundEven(_ v: Double) -> Double { v.rounded(.toNearestOrEven) }

/// Gruppen müssen zusammenhängen und mindestens zwei Übungen haben. Vergibt fortlaufende Nummern.
func normalizeGroups(_ items: inout [Item]) {
    var start = 0, next = 0
    var numbers = [Int](repeating: 0, count: items.count), kinds = [String](repeating: "", count: items.count)
    while start < items.count {
        let end = groupEnd(items, start), size = end - start
        if items[start].groupId != 0 && size > 1 {
            next += 1
            var kind = items[start].groupType
            let fits = (kind == "superset" && size == 2) || (kind == "triset" && size == 3) || kind == "circuit"
            if !fits { kind = size == 2 ? "superset" : size == 3 ? "triset" : "circuit" }
            for n in start..<end { numbers[n] = next; kinds[n] = kind }
        }
        start = end
    }
    for n in items.indices { items[n].groupId = numbers[n]; items[n].groupType = kinds[n] }
}

func groupEnd(_ items: [Item], _ start: Int) -> Int {
    var end = start + 1
    if items[start].groupId != 0 { while end < items.count && items[end].groupId == items[start].groupId { end += 1 } }
    return end
}

/// Geschätztes Maximum nach Epley. Über 15 Wiederholungen wird die Schätzung zu ungenau.
func oneRepMax(_ weight: Double, _ reps: Int) -> Double {
    guard weight > 0, (1...15).contains(reps) else { return 0 }
    return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
}

func roundWeight(_ kg: Double, _ unit: String = "kg") -> Double {
    unit == "lb" ? toKg(roundEven(fromKg(kg, "lb") / 5) * 5, "lb") : roundEven(kg / 2.5) * 2.5
}

/// "3-1-1-0" -> 5 Sekunden pro Wiederholung, X zählt als 1.
func tempoSeconds(_ tempo: String) -> Double {
    var parts = tempo.uppercased().replacingOccurrences(of: "/", with: "-").split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    if parts.count == 1, (3...4).contains(parts[0].count), parts[0].allSatisfy({ "0123456789X".contains($0) }) { parts = parts[0].map(String.init) }
    guard parts.count >= 2 else { return 0 }
    var total = 0.0
    for p in parts {
        guard let v = p == "X" ? 1 : Double(p) else { return 0 }
        total += v
    }
    return total
}

func setSeconds(_ s: SetSpec) -> Double {
    if s.duration > 0 { return Double(s.duration) }
    let tempo = tempoSeconds(s.tempo)
    return Double(s.reps) * (tempo > 0 ? tempo : 3.5) + Double(s.hold * max(1, s.reps))
}

struct Step: Equatable { var item: Int; var set: Int; var rest: Int }

/// Reihenfolge aller Sätze. In Gruppen wechseln sich die Übungen ab, Pause gibt es erst nach der Runde.
func sequence(_ items: [Item]) -> [Step] {
    var steps: [Step] = [], start = 0
    while start < items.count {
        let end = groupEnd(items, start)
        if end - start == 1 {
            let sets = items[start].sets
            for (n, s) in sets.enumerated() {
                let dropFollows = n + 1 < sets.count && sets[n + 1].type == .drop
                steps.append(Step(item: start, set: n, rest: dropFollows ? 0 : s.rest))
            }
        } else {
            let rounds = (start..<end).map { items[$0].sets.count }.max() ?? 0
            for r in 0..<rounds {
                let members = (start..<end).filter { r < items[$0].sets.count }
                for i in members { steps.append(Step(item: i, set: r, rest: i == members.last ? items[i].sets[r].rest : 0)) }
            }
        }
        start = end
    }
    return steps
}

func segmentSeconds(_ s: Segment) -> Int {
    if s.duration > 0 { return s.duration }
    return s.distance > 0 && s.speed > 0 ? Int(roundEven(s.distance / s.speed * 3600)) : 0
}
func segmentDistance(_ s: Segment) -> Double { s.distance > 0 ? s.distance : s.speed * Double(s.duration) / 3600 }

func estimateSeconds(_ w: Workout) -> Int {
    if w.isCardio { return w.segments.reduce(0) { $0 + segmentSeconds($1) } }
    let steps = sequence(w.items)
    var total = steps.reduce(0.0) { $0 + setSeconds(w.items[$1.item].sets[$1.set]) + Double($1.rest) }
    if let last = steps.last { total -= Double(last.rest) }
    return Int(roundEven(total + Double(45 * max(0, w.items.count - 1))))
}

func warmupSets(for work: SetSpec, unit: String) -> [SetSpec] {
    [(0.4, 10, 45), (0.6, 6, 60), (0.8, 3, 90)].map { SetSpec(type: .warmup, reps: $0.1, weight: roundWeight(work.weight * $0.0, unit), rest: $0.2) }
}

func dropSets(after last: SetSpec, unit: String, count: Int = 2) -> [SetSpec] {
    var result: [SetSpec] = [], weight = last.weight
    for _ in 0..<count {
        weight = roundWeight(weight * 0.8, unit)
        result.append(SetSpec(type: .drop, reps: last.reps, weight: weight, rest: last.rest, tempo: last.tempo))
    }
    return result
}

enum Suggestion: String, Codable { case plan = "", same, up }

/// Schlägt aus den Sätzen der letzten Einheit die nächsten vor.
func nextSets(_ item: Item, _ previous: [SetResult]) -> ([SetSpec], Suggestion) {
    var sets = item.sets
    let rule = item.progression
    let before = previous.filter { $0.type == .work }
    let work = sets.indices.filter { sets[$0].type == .work }
    guard rule.type != .none, !before.isEmpty, !work.isEmpty else { return (sets, .plan) }
    let targets = work.map { sets[$0] }
    let head = Array(before.prefix(targets.count))
    let complete = before.count >= targets.count
    let more = max(1, Int(roundEven(rule.step)))
    var up = false
    for (n, i) in work.enumerated() {
        let last = before[min(n, before.count - 1)]
        if last.weight > 0 { sets[i].weight = last.weight }
        if sets[i].duration > 0 {
            sets[i].duration = max(sets[i].duration, last.duration)
            if rule.type == .reps && complete && last.duration >= targets[n].duration {
                sets[i].duration = last.duration + more
                up = true
            }
            continue
        }
        switch rule.type {
        case .linear:
            if complete && zip(head, targets).allSatisfy({ $0.reps >= $1.reps }) { sets[i].weight += rule.step; up = true }
        case .double:
            if complete && head.allSatisfy({ $0.reps >= rule.max }) {
                sets[i].weight += rule.step
                sets[i].reps = rule.min
                up = true
            } else {
                sets[i].reps = max(rule.min, min(rule.max, last.reps + 1))
            }
        case .reps:
            up = up || complete
            sets[i].reps = max(sets[i].reps, complete ? last.reps + more : last.reps)
        case .none: break
        }
    }
    return (sets, up ? .up : .same)
}

/// Verringert Gewicht und Satzzahl für eine Entlastungswoche.
func deload(_ items: [Item], _ percent: Int) -> [Item] {
    guard percent < 100 else { return items }
    return items.map { item in
        var item = item
        let work = item.sets.filter { $0.type == .work }.count
        let keep = max(1, Int(roundEven(Double(work * percent) / 100)))
        var seen = 0
        item.sets = item.sets.filter { s in
            if s.type == .drop { return false }
            if s.type == .work { seen += 1; return seen <= keep }
            return true
        }
        for n in item.sets.indices { item.sets[n].weight = roundWeight(item.sets[n].weight * (1 - Double(100 - percent) / 100 * 0.5), item.unit) }
        return item
    }
}

func intervals(warmup: Int, work: Int, rest: Int, rounds: Int, cooldown: Int, workSpeed: Double = 0, restSpeed: Double = 0) -> [Segment] {
    var result: [Segment] = warmup > 0 ? [Segment(.warmup, warmup, speed: restSpeed, zone: 2)] : []
    for n in 0..<max(0, rounds) {
        result.append(Segment(.work, work, speed: workSpeed, zone: 4))
        if rest > 0 && n + 1 < rounds { result.append(Segment(.rest, rest, speed: restSpeed, zone: 1)) }
    }
    if cooldown > 0 { result.append(Segment(.cooldown, cooldown, speed: restSpeed, zone: 1)) }
    return result
}

/// Termine eines Plans. Die erste Woche ist die Woche von `start`, frühere Tage entfallen.
func planEntries(_ plan: Plan, from start: Tag) -> [ScheduleEntry] {
    let series = UUID().uuidString
    return (0..<plan.weeks).flatMap { week in
        plan.days.compactMap { d -> ScheduleEntry? in
            let day = start.monday + (week * 7 + d.weekday)
            guard day >= start else { return nil }
            let light = plan.deloadEvery > 0 && (week + 1) % plan.deloadEvery == 0
            return ScheduleEntry(date: day.text, workoutId: d.workout.isEmpty ? nil : d.workout, loadPercent: light ? 60 : 100, series: series)
        }
    }
}
