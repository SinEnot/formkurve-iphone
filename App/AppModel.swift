import Foundation
import Observation

struct Notice: Equatable { var title: String; var text: String }

/// Verbindet Daten, Speicher und Oberfläche.
@MainActor
@Observable
final class AppModel {
    private(set) var library = Library()
    private(set) var live: LiveTraining?
    var showLive = false
    var notice: Notice?
    let inhalt: Inhalt

    @ObservationIgnored private var storage: Storage?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var lookup: [String: Exercise] = [:]
    @ObservationIgnored let sound = Sound()
    @ObservationIgnored let reminders = Reminders()

    init() {
        guard let url = Bundle.main.url(forResource: "inhalt", withExtension: "json"), let data = try? Data(contentsOf: url),
              let content = try? JSON.decoder.decode(Inhalt.self, from: data) else { fatalError("inhalt.json fehlt in der App") }
        inhalt = content
        do {
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let store = try Storage(base.appendingPathComponent("Formkurve"))
            storage = store
            switch store.load() {
            case .fresh: break
            case .normal(let l): library = l
            case .rescued(let l):
                library = l
                notice = Notice(title: "Daten gerettet", text: "Die letzte Datei war beschädigt. Der Stand davor wurde geladen.")
            case .unreadable:
                notice = Notice(title: "Daten nicht lesbar", text: "Die gespeicherte Datei ist beschädigt und wurde aufgehoben. Du kannst unter „Mehr“ eine Sicherung laden.")
            }
            live = store.loadActive()
        } catch {
            notice = Notice(title: "Speichern nicht möglich", text: error.localizedDescription)
        }
        installTemplates()
        rebuildLookup()
        if live != nil { showLive = true }
    }

    /// Fehlende mitgelieferte Vorlagen ergänzen. Geänderte bleiben unberührt.
    private func installTemplates() {
        let known = Set(library.workouts.compactMap(\.key))
        library.workouts += inhalt.workouts.filter { !known.contains($0.key ?? "") }
    }

    // MARK: Speichern

    func change(_ edit: (inout Library) -> Void) {
        edit(&library)
        rebuildLookup()
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.write() }
        }
    }

    func saveNow() {
        pending?.cancel()
        write()
        storeLive()
    }

    private func write() {
        do { try storage?.save(library) } catch {
            notice = Notice(title: "Speichern fehlgeschlagen", text: error.localizedDescription)
        }
    }

    private func storeLive() {
        do { try storage?.saveActive(live) } catch {
            notice = Notice(title: "Speichern fehlgeschlagen", text: error.localizedDescription)
        }
    }

    // MARK: Übungen

    private func rebuildLookup() {
        lookup = Dictionary(inhalt.exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for e in library.exercises { lookup[e.id] = e }
    }

    func exercise(_ id: String) -> Exercise { lookup[id] ?? Exercise(name: "Unbekannte Übung") }
    func find(_ id: String) -> Exercise? { lookup[id] }

    var exercises: [Exercise] {
        let own = library.exercises, ids = Set(own.map(\.id))
        let all = own + inhalt.exercises.filter { !ids.contains($0.id) }
        return all.filter { !$0.archived }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func save(_ e: Exercise) {
        change { l in
            if let n = l.exercises.firstIndex(where: { $0.id == e.id }) { l.exercises[n] = e } else { l.exercises.append(e) }
        }
    }

    /// Benutzte und mitgelieferte Übungen werden nur ausgeblendet, damit der Verlauf stimmt.
    func remove(_ e: Exercise) {
        let used = library.workouts.contains { $0.items.contains { $0.exerciseId == e.id } } || library.sessions.contains { $0.sets.contains { $0.exerciseId == e.id } }
        if e.key != nil || used || live?.items.contains(where: { $0.exerciseId == e.id }) == true {
            var hidden = e
            hidden.archived = true
            save(hidden)
        } else {
            change { $0.exercises.removeAll { $0.id == e.id } }
        }
    }

    func alternatives(_ e: Exercise) -> [Exercise] {
        let same = exercises.filter { $0.muscle == e.muscle && $0.id != e.id }
        return Array(same.sorted { ($0.pattern == e.pattern ? 0 : 1, abs($0.level - e.level), $0.name) < ($1.pattern == e.pattern ? 0 : 1, abs($1.level - e.level), $1.name) }.prefix(6))
    }

    // MARK: Workouts

    var unit: String { library.settings.unit }
    func weight(_ kg: Double, _ digits: Int = 1) -> String { weightText(kg, unit, digits) }
    func workout(_ id: String?) -> Workout? { library.workouts.first { $0.id == id } }

    func save(_ w: Workout) {
        var w = w
        normalizeGroups(&w.items)
        if let old = workout(w.id), old.sameContent(as: w) { return }
        w.updatedAt = localStamp()
        change { l in
            if let n = l.workouts.firstIndex(where: { $0.id == w.id }) { l.workouts[n] = w } else { l.workouts.append(w) }
        }
    }

    func copy(_ w: Workout) -> Workout {
        var c = w
        c.id = UUID().uuidString
        c.key = nil
        c.isTemplate = false
        let names = Set(library.workouts.map(\.name))
        var name = w.key == nil ? w.name + " (Kopie)" : w.name + " (eigenes)", n = 2
        while names.contains(name) { name = w.name + " (\(n))"; n += 1 }
        c.name = name
        save(c)
        return c
    }

    func deleteWorkout(_ w: Workout) {
        change { l in
            l.workouts.removeAll { $0.id == w.id }
            l.schedule.removeAll { $0.workoutId == w.id && $0.status == "planned" }
        }
    }

    func original(_ w: Workout) -> Workout? { w.key.flatMap { key in inhalt.workouts.first { $0.key == key } } }
    func reset(_ w: Workout) { if let o = original(w) { save(o) } }

    // MARK: Live-Training

    func start(_ w: Workout, entry: ScheduleEntry? = nil) {
        guard live == nil else {
            notice = Notice(title: "Es läuft schon ein Training", text: "Schließe es zuerst ab oder verwirf es.")
            return
        }
        guard !w.isEmpty else {
            notice = Notice(title: "Noch leer", text: "Füge zuerst eine Übung oder einen Abschnitt hinzu.")
            return
        }
        var plan = w
        if let entry, entry.loadPercent < 100 { plan.items = deload(w.items, entry.loadPercent) }
        plan.items.removeAll { $0.sets.isEmpty }
        let sessions = library.sessions
        let light = (entry?.loadPercent ?? 100) < 100
        var new = LiveTraining(plan) { light ? [] : Statistik.lastSets(sessions, $0) }
        new.scheduleId = entry?.id
        live = new
        storeLive()
        if library.settings.restNotification { reminders.askPermission() }
        remind()
        showLive = true
    }

    func updateLive(_ edit: (inout LiveTraining) -> Void) {
        guard var l = live else { return }
        let rest = l.rest?.end, segment = l.segment, running = l.watch.running
        edit(&l)
        live = l
        storeLive()
        if l.rest?.end != rest || l.segment != segment || l.watch.running != running { remind() }
    }

    /// Läuft mehrmals pro Sekunde, solange das Training offen ist.
    func tick() {
        guard let l = live else { return }
        let now = Date()
        if let r = l.rest, r.running, r.remaining(now) <= 0 {
            live?.rest = nil
            storeLive()
            // War die App gesperrt, kam der Hinweis schon als Mitteilung.
            if let end = r.end, now.timeIntervalSince(end) < 2, library.settings.sound { sound.play(.done) }
        }
        guard l.workout.isCardio, l.watch.running else { return }
        var moved = l
        moved.rest = live?.rest
        if moved.advance(now) > 0 {
            live = moved
            storeLive()
            if library.settings.sound { sound.play(moved.segment >= moved.workout.segments.count ? .done : .change) }
        }
    }

    /// Mitteilungen für Pausenende und Abschnittswechsel, damit es auch bei gesperrtem Bildschirm klappt.
    private func remind() {
        reminders.clear()
        guard library.settings.restNotification, let l = live else { return }
        if let end = l.rest?.end, end > Date() {
            let next = l.nextStep.map { exercise(l.items[$0.item].exerciseId).name } ?? ""
            reminders.add(at: end, title: "Pause vorbei", text: next.isEmpty ? "Weiter geht’s." : "Weiter mit \(next).")
        }
        guard l.workout.isCardio, l.watch.running, let left = l.segmentRemaining() else { return }
        var time = Date().addingTimeInterval(left)
        for n in (l.segment + 1)..<max(l.segment + 2, min(l.workout.segments.count + 1, l.segment + 41)) {
            guard l.workout.segments.indices.contains(n) else {
                reminders.add(at: time, title: "Geschafft", text: "Alle Abschnitte sind vorbei.")
                break
            }
            let s = l.workout.segments[n]
            reminders.add(at: time, title: s.kind.title, text: segmentText(s))
            let length = segmentSeconds(s)
            if length == 0 { break }
            time = time.addingTimeInterval(Double(length))
        }
    }

    func segmentText(_ s: Segment) -> String {
        var parts: [String] = []
        if segmentSeconds(s) > 0 { parts.append(clock(segmentSeconds(s))) }
        if s.distance > 0 { parts.append("\(number(s.distance, 2)) km") }
        if s.speed > 0 { parts.append("\(number(s.speed)) km/h, \(paceText(s.speed))") }
        if s.incline > 0 { parts.append("\(number(s.incline)) % Steigung") }
        if s.resistance > 0 { parts.append("Widerstand \(s.resistance)") }
        if s.heartRate > 0 { parts.append("Puls \(s.heartRate)") }
        if s.zone > 0 { parts.append("Zone \(s.zone)") }
        return parts.isEmpty ? "offenes Ende" : parts.joined(separator: ", ")
    }

    func discardLive() {
        live = nil
        storeLive()
        reminders.clear()
        showLive = false
    }

    /// Speichert das Training und liefert neue Rekorde.
    func finish(duration: Int, distance: Double, heartRate: Int, notes: String) -> [NewRecord] {
        guard let l = live else { return [] }
        var s = l.session(duration: duration)
        (s.distance, s.heartRate, s.notes) = (distance, heartRate, notes)
        change { lib in
            lib.sessions.append(s)
            let today = Tag.today.text
            let entry = lib.schedule.firstIndex { $0.id == l.scheduleId } ?? lib.schedule.firstIndex { $0.date == today && $0.status == "planned" && $0.workoutId == l.workout.id }
            if let entry { lib.schedule[entry].status = "done" }
        }
        pending?.cancel()
        do {
            // Erst wenn das Ergebnis sicher gespeichert ist, wird der Zwischenstand gelöscht.
            try storage?.save(library)
            live = nil
            storeLive()
            reminders.clear()
        } catch {
            change { $0.sessions.removeAll { $0.id == s.id } }
            notice = Notice(title: "Speichern fehlgeschlagen", text: "Dein Training läuft weiter. \(error.localizedDescription)")
            return []
        }
        return Statistik.newRecords(s, library.sessions)
    }

    // MARK: Dateien

    private func temporary(_ name: String, _ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    func exchangeFile() throws -> URL {
        try temporary("Formkurve-iPhone-\(Tag.today.text).json", JSON.encoder.encode(Exchange(library, inhalt)))
    }

    func backupFile() throws -> URL {
        struct Backup: Encodable { var app = "Formkurve"; var type = "phone-backup"; var library: Library }
        return try temporary("Formkurve-Sicherung-\(Tag.today.text).json", JSON.encoder.encode(Backup(library: library)))
    }

    /// Datei aus der Dateiauswahl oder aus „Öffnen mit“.
    func openFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            if let backup = try? readBackup(data) {
                pendingBackup = backup
                return
            }
            let file = try Exchange.read(data)
            var new = library
            let result = try file.merge(into: &new, inhalt)
            change { $0 = new }
            saveNow()
            notice = Notice(title: "Abgleich fertig", text: result.text)
        } catch {
            notice = Notice(title: "Datei nicht übernommen", text: error.localizedDescription)
        }
    }

    /// Eine geladene Sicherung, die noch bestätigt werden muss.
    var pendingBackup: Library?

    private func readBackup(_ data: Data) throws -> Library {
        struct Backup: Decodable { var type: String; var library: Library }
        let b = try JSON.decoder.decode(Backup.self, from: data)
        guard b.type == "phone-backup" else { throw FormkurveError("Keine Sicherung") }
        return b.library
    }

    func restoreBackup() {
        guard let new = pendingBackup else { return }
        pendingBackup = nil
        guard live == nil else {
            notice = Notice(title: "Es läuft noch ein Training", text: "Schließe es zuerst ab.")
            return
        }
        change { $0 = new }
        installTemplates()
        saveNow()
        notice = Notice(title: "Sicherung geladen", text: "Alle Daten sind auf dem Stand der Sicherung.")
    }
}
