import Foundation

struct LiveSet: Codable, Equatable, Identifiable {
    var uid = UUID()
    var target: SetSpec
    var reps: Int
    var weight: Double
    var duration: Int
    var rpe: Double?
    var done = false
    var id: UUID { uid }

    init(_ target: SetSpec) { (self.target, reps, weight, duration) = (target, target.reps, target.weight, target.duration) }
}

/// Ein laufendes Training. Der ganze Zustand wird nach jeder Änderung gespeichert.
struct LiveTraining: Codable {
    var workout: Workout
    var live: [[LiveSet]] = []
    var hints: [Suggestion] = []
    var current = 0
    var watch = Stopwatch()
    var rest: Countdown?
    var segment = 0
    var segmentStart = 0.0
    var startedAt: String
    var scheduleId: String?
    var savedAt = Date()

    init(_ workout: Workout, now: Date = Date(), previous: (String) -> [SetResult]) {
        self.workout = workout
        startedAt = localStamp(now)
        for item in workout.items {
            let (sets, hint) = nextSets(item, previous(item.exerciseId))
            live.append(sets.map(LiveSet.init))
            hints.append(hint)
        }
        watch.start(now)
    }

    var items: [Item] { workout.items }

    var steps: [Step] {
        var view = workout.items
        for n in view.indices { view[n].sets = live[n].map(\.target) }
        return sequence(view)
    }

    /// Nächster offener Satz, ausgehend von der aktuellen Übung oder ihrer Gruppe.
    var nextStep: Step? {
        let open = steps.filter { !live[$0.item][$0.set].done }
        let group = items.indices.contains(current) ? items[current].groupId : 0
        return open.first { $0.item == current || (group != 0 && items[$0.item].groupId == group) } ?? open.first
    }

    /// Hakt einen Satz ab, springt zur nächsten Übung und startet die Pause.
    mutating func complete(_ item: Int, _ set: Int, done: Bool = true, now: Date = Date()) {
        live[item][set].done = done
        current = item
        rest = nil
        if done { carryWeight(item, set) }
        guard done, let next = nextStep else { return }
        let seconds = steps.first { $0.item == item && $0.set == set }?.rest ?? 0
        current = next.item
        if seconds > 0 { rest = Countdown(seconds: Double(seconds), now: now) }
    }

    /// Trägt das Gewicht in die folgenden Sätze derselben Art ein, wenn dort noch keins steht.
    private mutating func carryWeight(_ item: Int, _ set: Int) {
        let from = live[item][set]
        guard from.weight > 0 else { return }
        for n in live[item].indices where n > set && !live[item][n].done && live[item][n].weight == 0 && live[item][n].target.type == from.target.type {
            live[item][n].weight = from.weight
        }
    }

    mutating func addSet(_ item: Int) {
        var spec = SetSpec()
        if let last = live[item].last {
            spec = last.target
            (spec.reps, spec.weight, spec.duration) = (last.reps, last.weight, last.duration)
        }
        live[item].append(LiveSet(spec))
    }

    mutating func removeSet(_ item: Int, _ set: Int) { if live[item].count > 1 { live[item].remove(at: set) } }

    /// Tauscht die Übung. Schon erledigte Sätze bleiben bei der alten Übung.
    mutating func replace(_ item: Int, with exerciseId: String, previous: [SetResult]) {
        let done = live[item].filter(\.done)
        var open = live[item].filter { !$0.done }
        if open.isEmpty { open = [LiveSet(live[item].last?.target ?? SetSpec())] }
        let kg = previous.first { $0.type == .work }?.weight ?? 0
        for n in open.indices { open[n].weight = kg; open[n].target.weight = kg }
        var new = items[item]
        new.uid = UUID()
        new.alternatives = new.alternatives.filter { $0 != exerciseId } + [new.exerciseId]
        new.exerciseId = exerciseId
        if done.isEmpty {
            workout.items[item] = new
            live[item] = open
            hints[item] = .plan
        } else {
            workout.items[item].groupId = 0
            new.groupId = 0
            live[item] = done
            workout.items.insert(new, at: item + 1)
            live.insert(open, at: item + 1)
            hints.insert(.plan, at: item + 1)
            normalizeGroups(&workout.items)
            current = item + 1
        }
    }

    mutating func addExercise(_ e: Exercise, unit: String) {
        let spec = e.timed ? SetSpec(reps: 0, rest: 60, duration: 30) : SetSpec()
        workout.items.append(Item(e.id, [spec], unit: unit))
        live.append((0..<3).map { _ in LiveSet(spec) })
        hints.append(.plan)
        current = items.count - 1
    }

    var doneSets: Int { live.joined().filter(\.done).count }
    var totalSets: Int { live.joined().count }
    var volume: Double { live.joined().filter { $0.done && $0.target.type != .warmup }.reduce(0) { $0 + Double($1.reps) * $1.weight } }

    var results: [SetResult] {
        zip(items, live).enumerated().flatMap { n, pair in
            pair.1.enumerated().filter(\.element.done).map { k, s in
                SetResult(exerciseId: pair.0.exerciseId, itemPosition: n, position: k, type: s.target.type, reps: s.reps, weight: s.weight, duration: s.duration, rpe: s.rpe)
            }
        }
    }

    // Ausdauer

    func segmentRemaining(_ now: Date = Date()) -> Double? {
        guard workout.segments.indices.contains(segment) else { return nil }
        let length = Double(segmentSeconds(workout.segments[segment]))
        return length > 0 ? max(0, length - (watch.elapsed(now) - segmentStart)) : nil
    }

    /// Wechselt abgelaufene Abschnitte, auch mehrere auf einmal.
    @discardableResult mutating func advance(_ now: Date = Date()) -> Int {
        var changes = 0
        while workout.segments.indices.contains(segment) {
            let length = Double(segmentSeconds(workout.segments[segment]))
            if length == 0 || watch.elapsed(now) - segmentStart < length { break }
            segmentStart += length
            segment += 1
            changes += 1
        }
        return changes
    }

    mutating func jump(_ offset: Int, now: Date = Date()) {
        segment = clamp(segment + offset, 0, workout.segments.count)
        segmentStart = watch.elapsed(now)
    }

    /// Geplante Strecke der schon begonnenen Abschnitte, als Vorschlag beim Abschließen.
    func plannedDistance(_ now: Date = Date()) -> Double {
        workout.segments.enumerated().reduce(0) { sum, e in
            if e.offset < segment { return sum + segmentDistance(e.element) }
            guard e.offset == segment else { return sum }
            let length = Double(segmentSeconds(e.element))
            return sum + (length > 0 ? segmentDistance(e.element) * min(1, (watch.elapsed(now) - segmentStart) / length) : 0)
        }
    }

    /// Nach einem Absturz oder Beenden zählt die Zeit ohne App nicht mit, wenn sie länger als 10 Minuten war.
    mutating func restored(_ now: Date = Date()) {
        if watch.running && now.timeIntervalSince(savedAt) > 600 { watch.pause(savedAt) }
        if let r = rest, r.remaining(now) <= 0 { rest = nil }
        current = clamp(current, 0, max(0, items.count - 1))
    }

    var isConsistent: Bool { live.count == items.count && hints.count == items.count && live.allSatisfy { !$0.isEmpty } }

    func session(duration: Int) -> Session {
        var s = Session(name: workout.name, kind: workout.kind, startedAt: startedAt)
        s.workoutId = workout.id
        s.activity = workout.activity
        s.duration = duration
        s.sets = results
        return s
    }
}
