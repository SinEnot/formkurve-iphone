import Foundation

// Prüfungen der Logik ohne Oberfläche. Aufruf: siehe LIESMICH.md, Abschnitt „Tests“.
var checks = 0, failures = 0
func check(_ ok: Bool, _ text: String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FEHLER Zeile \(line): \(text)") }
}
func throwing(_ body: () throws -> Void) -> Bool { do { try body(); return false } catch { return true } }

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let inhalt = try JSON.decoder.decode(Inhalt.self, from: Data(contentsOf: root.appendingPathComponent("Inhalt/inhalt.json")))

// Mitgelieferte Daten
check(inhalt.exercises.count == 111 && inhalt.workouts.count == 41 && inhalt.plans.count == 5, "Anzahl")
let exerciseIds = Set(inhalt.exercises.map(\.id)), workoutIds = Set(inhalt.workouts.map(\.id))
check(inhalt.workouts.allSatisfy { !$0.isEmpty && $0.items.allSatisfy { exerciseIds.contains($0.exerciseId) } }, "Übungen der Vorlagen")
check(inhalt.plans.allSatisfy { $0.days.allSatisfy { $0.workout.isEmpty || workoutIds.contains($0.workout) } }, "Workouts der Pläne")
check(inhalt.exercises.allSatisfy { e in inhalt.poses.contains { $0.id == e.pattern } }, "Zeichnungen")

// Zeit und Zahlen
check(Tag("2026-12-27")!.weekday == 6 && Tag("2026-12-27")!.monday.text == "2026-12-21", "Wochentag")
check((Tag("2026-02-28")! + 1).text == "2026-03-01" && Tag("2024-02-29") != nil && Tag("2026-02-29") == nil && Tag("Unsinn") == nil, "Kalender")
check((-900...900).allSatisfy { Tag(Tag(number: 20000 + $0).text)?.number == 20000 + $0 }, "Tage hin und zurück")
let berlin = TimeZone(identifier: "Europe/Berlin")!
check(localStamp(Date(timeIntervalSince1970: 1_782_860_400), in: berlin) == "2026-07-01T01:00:00", "Sommerzeit")
check(Tag(Date(timeIntervalSince1970: 1_782_860_400), in: berlin).text == "2026-07-01", "Tag am eigenen Ort")
check(number(1234.5) == "1.234,5" && number(80) == "80" && number(-0.04) == "0" && number(1234567, 0) == "1.234.567" && number(100, 0) == "100" && number(0.25, 2) == "0,25", "Zahlen")
check(clock(75) == "1:15" && clock(3700) == "1:01:40" && parseNumber("82,5") == 82.5 && parseNumber("abc") == nil && parseNumber("-1") == nil, "Uhr und Eingabe")
check(abs(toKg(fromKg(80, "lb"), "lb") - 80) < 1e-9 && paceText(12) == "5:00 min/km", "Einheiten")

// Gleiche Ergebnisse wie die Windows-Version
struct Fall: Decodable { var workout: Workout; var previous: [SetResult]; var next: [SetSpec]; var why: String; var steps: [[Int]]; var seconds: Int; var percent: Int; var deload: [[SetSpec]] }
func close(_ a: [SetSpec], _ b: [SetSpec]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.type == $1.type && $0.reps == $1.reps && abs($0.weight - $1.weight) < 1e-6 && $0.duration == $1.duration && $0.rest == $1.rest }
}
if CommandLine.arguments.count > 2 {
    let folder = URL(fileURLWithPath: CommandLine.arguments[2])
    for (n, f) in try JSON.decoder.decode([Fall].self, from: Data(contentsOf: folder.appendingPathComponent("faelle.json"))).enumerated() {
        let (sets, why) = nextSets(f.workout.items[0], f.previous)
        check(close(sets, f.next) && why.rawValue == f.why, "Steigerung \(n)")
        check(sequence(f.workout.items).map { [$0.item, $0.set, $0.rest] } == f.steps, "Reihenfolge \(n)")
        check(estimateSeconds(f.workout) == f.seconds, "Dauer \(n): \(estimateSeconds(f.workout)) statt \(f.seconds)")
        check(zip(deload(f.workout.items, f.percent), f.deload).allSatisfy { close($0.sets, $1) }, "Deload \(n)")
    }
    // Datei vom PC einlesen, zweimal, und eine eigene zurückgeben
    let pc = try Exchange.read(Data(contentsOf: folder.appendingPathComponent("pc.json")))
    var library = Library()
    library.workouts = inhalt.workouts
    let first = try pc.merge(into: &library, inhalt)
    print(first.text)
    check(first.sessions == pc.sessions.count && first.sessions > 20 && first.exercises == 1 && first.workouts >= 2, "Übernahme vom PC")
    let again = library
    check(try pc.merge(into: &library, inhalt) == MergeResult() && library == again, "Zweites Einlesen ändert nichts")
    let own = library.workouts.first { $0.name == "Von PC" }!
    check(library.exercises.contains { $0.id == own.items[0].exerciseId && $0.timed && $0.name == "Meine Übung" }, "Eigene Übung zugeordnet")
    check(own.items[1].unit == "lb" && own.items[1].sets[0].rpe == 8.5 && own.items[1].sets[0].tempo == "3-1-1-0" && own.items[1].alternatives == [own.items[0].exerciseId], "Werte erhalten")
    var s = Session(name: "Vom iPhone", startedAt: "2026-12-28T10:00:00")
    s.duration = 1800
    s.sets = [SetResult(exerciseId: "bench", reps: 5, weight: 87.5, rpe: 9), SetResult(exerciseId: own.items[0].exerciseId, position: 1, duration: 40)]
    library.sessions.append(s)
    let at = library.workouts.firstIndex { $0.name == "Von PC" }!
    library.workouts[at].notes = "am iPhone geändert"
    library.workouts[at].updatedAt = "2099-01-01T00:00:00"
    library.workouts.append(Workout(name: "Neu vom iPhone", items: [Item("squat", [SetSpec()])]))
    library.weights.append(WeightEntry(date: "2030-01-01", kg: 77))
    try JSON.encoder.encode(Exchange(library, inhalt)).write(to: folder.appendingPathComponent("iphone.json"))
    var broken = pc
    broken.exercises.removeAll()
    var copy = again
    check(throwing { _ = try broken.merge(into: &copy, inhalt) } && copy == again, "Fehlende Übung: nichts geändert")
}
check(throwing { _ = try Exchange.read(Data("{}".utf8)) } && throwing { _ = try Exchange.read(Data("{\"app\":\"Formkurve\",\"type\":\"all\"}".utf8)) }, "Falsche Dateien")

// Laufendes Training
var t0 = Date(timeIntervalSince1970: 1_800_000_000)
var work = Workout(name: "Test", items: [Item("bench", [SetSpec(rest: 60), SetSpec(rest: 60)]), Item("squat", [SetSpec(rest: 30)])])
var live = LiveTraining(work, now: t0) { _ in [] }
live.complete(0, 0, now: t0)
check(live.rest?.remaining(t0 + 20) == 40 && live.current == 0, "Pause nach dem Satz")
live.rest?.pause(t0 + 20)
check(live.rest?.remaining(t0 + 500) == 40, "Pause angehalten")
live.rest?.resume(t0 + 500); live.rest?.add(15, now: t0 + 500)
check(live.rest?.remaining(t0 + 510) == 45, "Pause verlängert")
live.complete(0, 1, now: t0)
check(live.current == 1, "Nächste Übung")
live.complete(1, 0, now: t0)
check(live.rest == nil && live.nextStep == nil && live.doneSets == 3, "Ende ohne Pause")
live.complete(1, 0, done: false)
check(live.nextStep == Step(item: 1, set: 0, rest: 30), "Haken entfernt")
live = LiveTraining(work, now: t0) { _ in [] }
live.live[0][0].weight = 40
live.complete(0, 0, now: t0)
check(live.live[0][1].weight == 40 && live.live[1][0].weight == 0, "Gewicht für die nächsten Sätze")
live.replace(0, with: "db_bench", previous: [SetResult(exerciseId: "db_bench", weight: 30)])
check(live.items.map(\.exerciseId) == ["bench", "db_bench", "squat"] && live.live.map(\.count) == [1, 1, 1] && live.live[1][0].weight == 30 && live.isConsistent, "Ersetzen behält erledigte Sätze")
live.addExercise(inhalt.exercises.first { $0.id == "plank" }!, unit: "kg")
check(live.live[3].count == 3 && live.live[3][0].duration == 30 && live.isConsistent, "Übung hinzugefügt")
var cardio = Workout(name: "Lauf", kind: "cardio", segments: [Segment(.warmup, 10, speed: 9), Segment(.work, 10), Segment(.cooldown, 10)])
var run = LiveTraining(cardio, now: t0) { _ in [] }
check(run.advance(t0 + 25) == 2 && run.segment == 2 && run.segmentRemaining(t0 + 25) == 5, "Abschnitte wechseln")
run.jump(-1, now: t0 + 25)
check(run.segment == 1 && run.segmentRemaining(t0 + 25) == 10, "Zurück")
check(run.advance(t0 + 5000) == 2 && run.segmentRemaining(t0 + 5000) == nil, "Alle Abschnitte vorbei")

// Speichern
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let storage = try Storage(folder)
if case .fresh = storage.load() {} else { check(false, "Neuer Speicher") }
var library = Library()
library.workouts = inhalt.workouts
library.sessions = [live.session(duration: 100)]
try storage.save(library)
if case .normal(let l) = storage.load() { check(l == library, "Gespeichert und geladen") } else { check(false, "Laden") }
library.settings.name = "Zweiter Stand"
try storage.save(library)
try Data("defekt".utf8).write(to: storage.file)
if case .rescued(let l) = storage.load() { check(l.workouts.count == 41 && l.settings.name.isEmpty, "Rettung aus der Kopie") } else { check(false, "Rettung") }
check(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix("beschaedigt") }, "Beschädigte Datei aufgehoben")
try storage.saveActive(live)
let back = storage.loadActive()
check(back?.live.map { $0.map(\.weight) } == live.live.map { $0.map(\.weight) } && back?.startedAt == live.startedAt, "Laufendes Training gespeichert")
check(storage.loadActive(Date() + 7200)?.watch.running == false, "Lange Unterbrechung zählt nicht mit")
try storage.saveActive(nil)
check(storage.loadActive() == nil, "Laufendes Training entfernt")

// Statistik und Pläne
func trained(_ day: String, _ sets: [(Int, Double)]) -> Session {
    var s = Session(name: "T", startedAt: day + "T10:00:00")
    s.sets = sets.map { SetResult(exerciseId: "bench", reps: $0.0, weight: $0.1) }
    return s
}
let history = [trained("2026-12-14", [(5, 80), (5, 80)]), trained("2026-12-21", [(5, 85)])]
check(Statistik.lastSets(history, "bench").map(\.weight) == [85], "Letzte Sätze")
check(Statistik.series(history, "bench", .volume, from: Tag("2026-12-01")!, to: Tag("2026-12-31")!).map(\.value) == [800, 425], "Volumen")
check(Statistik.newRecords(history[1], history).map(\.metric) == [.weight, .oneRm] && Statistik.newRecords(history[0], history).isEmpty, "Rekorde")
check(Statistik.streak(history, today: Tag("2026-12-27")!) == 2 && Statistik.streak(history, today: Tag("2026-12-29")!) == 2 && Statistik.streak(history, today: Tag("2027-01-10")!) == 0, "Serie")
let muscles = Statistik.muscleSets(history, from: Tag("2026-12-01")!) { id in inhalt.exercises.first { $0.id == id } }
check(muscles["chest"] == 3 && muscles["triceps"] == 1.5, "Muskeln")
check(Statistik.weekly(history, .count, weeks: 3, today: Tag("2026-12-27")!).map(\.value) == [0, 1, 1], "Wochen")
let entries = planEntries(inhalt.plans.first { $0.deloadEvery == 4 }!, from: Tag("2026-12-30")!)
check(entries.allSatisfy { Tag($0.date)! >= Tag("2026-12-30")! } && entries.contains { $0.loadPercent == 60 }, "Plan")

print("\(checks) Prüfungen, \(failures) Fehler")
exit(failures == 0 ? 0 : 1)
