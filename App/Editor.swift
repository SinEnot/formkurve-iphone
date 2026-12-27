import SwiftUI

/// Bearbeitet ein Workout. Jede Änderung wird sofort gespeichert.
struct EditorView: View {
    @Environment(AppModel.self) private var model
    let id: String
    @State private var draft: Workout?
    @State private var addItems = false
    @State private var makeIntervals = false

    var body: some View {
        Group {
            if let draft { form(Binding(get: { self.draft ?? draft }, set: { self.draft = $0 })) } else { ProgressView() }
        }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { EditButton() }
            KeyboardDone()
        }
        .onAppear { if draft == nil { draft = model.workout(id) } }
        .onChange(of: draft) { _, new in
            if let new, !new.name.trimmingCharacters(in: .whitespaces).isEmpty { model.save(new) }
        }
    }

    private func form(_ w: Binding<Workout>) -> some View {
        Form {
            Section {
                TextField("Name des Workouts", text: w.name)
                TextField("Notizen", text: w.notes, axis: .vertical)
            } footer: {
                if w.wrappedValue.name.trimmingCharacters(in: .whitespaces).isEmpty { Text("Gib dem Workout einen Namen, damit es gespeichert wird.").foregroundStyle(.red) }
            }
            if w.wrappedValue.isCardio { segments(w) } else { items(w) }
            Section("Angaben") {
                KatalogPicker(title: "Trainingsziel", list: Katalog.goals, selection: w.goal)
                KatalogPicker(title: "Kategorie", list: Katalog.categories, selection: w.category)
                KatalogPicker(title: "Niveau", list: Katalog.levels, selection: Binding(get: { String(w.wrappedValue.level) }, set: { w.wrappedValue.level = Int($0) ?? 1 }))
                KatalogPicker(title: "Ort", list: Katalog.locations, selection: w.location)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $addItems) {
            ExercisePicker(multiple: true) { chosen in w.wrappedValue.items += chosen.map(newItem) }
        }
        .sheet(isPresented: $makeIntervals) { IntervalSheet { w.wrappedValue.segments = $0 } }
    }

    private func newItem(_ e: Exercise) -> Item {
        let spec = e.timed ? SetSpec(reps: 0, rest: 60, duration: 30) : SetSpec()
        return Item(e.id, [spec, spec, spec], unit: model.unit)
    }

    // MARK: Kraft

    @ViewBuilder private func items(_ w: Binding<Workout>) -> some View {
        Section {
            ForEach(w.wrappedValue.items) { item in
                NavigationLink { ItemEditor(item: binding(w, item)) } label: { ItemRow(item: item) }
                    .contextMenu { menu(w, item) }
                    .swipeActions(edge: .leading) {
                        Button("Kopieren") { duplicate(w, item) }.tint(.blue)
                    }
            }
            .onDelete { rows in w.wrappedValue.items.remove(atOffsets: rows); tidy(w) }
            .onMove { from, to in w.wrappedValue.items.move(fromOffsets: from, toOffset: to); tidy(w) }
            Button { addItems = true } label: { Label("Übungen hinzufügen", systemImage: "plus") }
        } header: {
            Text("Übungen, etwa \(estimateSeconds(w.wrappedValue) / 60) min")
        } footer: {
            Text("Antippen zum Bearbeiten. Lange drücken, um Übungen zu einem Supersatz zu verbinden. „Bearbeiten“ oben rechts zeigt die Griffe zum Verschieben.")
        }
    }

    @ViewBuilder private func menu(_ w: Binding<Workout>, _ item: Item) -> some View {
        let list = w.wrappedValue.items
        if let n = list.firstIndex(where: { $0.uid == item.uid }) {
            if n + 1 < list.count && (list[n].groupId == 0 || list[n].groupId != list[n + 1].groupId) {
                Button("Mit nächster Übung verbinden", systemImage: "link") { join(w, n) }
            }
            if item.groupId > 0 {
                Button("Verbindung lösen", systemImage: "link.badge.plus") {
                    for k in list.indices where list[k].groupId == item.groupId { w.wrappedValue.items[k].groupId = 0 }
                    tidy(w)
                }
            }
            Button("Duplizieren", systemImage: "doc.on.doc") { duplicate(w, item) }
            Button("Entfernen", systemImage: "trash", role: .destructive) { w.wrappedValue.items.remove(at: n); tidy(w) }
        }
    }

    private func join(_ w: Binding<Workout>, _ n: Int) {
        var list = w.wrappedValue.items
        let a = list[n].groupId, b = list[n + 1].groupId, new = (list.map(\.groupId).max() ?? 0) + 1
        for k in list.indices where k == n || k == n + 1 || (a != 0 && list[k].groupId == a) || (b != 0 && list[k].groupId == b) { list[k].groupId = new }
        normalizeGroups(&list)
        w.wrappedValue.items = list
    }

    private func duplicate(_ w: Binding<Workout>, _ item: Item) {
        guard let n = w.wrappedValue.items.firstIndex(where: { $0.uid == item.uid }) else { return }
        var copy = w.wrappedValue.items[n]
        copy.uid = UUID()
        copy.groupId = 0
        let end = groupLast(w.wrappedValue.items, n)
        w.wrappedValue.items.insert(copy, at: end + 1)
        tidy(w)
    }

    private func groupLast(_ list: [Item], _ n: Int) -> Int { groupEnd(list, n) - 1 }
    private func tidy(_ w: Binding<Workout>) { normalizeGroups(&w.wrappedValue.items) }

    /// Über die Kennung, damit beim Löschen und Verschieben nie die falsche Übung getroffen wird.
    private func binding(_ w: Binding<Workout>, _ item: Item) -> Binding<Item> {
        Binding(get: { w.wrappedValue.items.first { $0.uid == item.uid } ?? item },
                set: { new in if let n = w.wrappedValue.items.firstIndex(where: { $0.uid == item.uid }) { w.wrappedValue.items[n] = new } })
    }

    // MARK: Ausdauer

    @ViewBuilder private func segments(_ w: Binding<Workout>) -> some View {
        Section { KatalogPicker(title: "Sportart", list: Katalog.activities, selection: w.activity) }
        Section {
            ForEach(w.wrappedValue.segments) { s in
                NavigationLink { SegmentEditor(segment: segmentBinding(w, s)) } label: { SegmentRow(segment: s) }
                    .swipeActions(edge: .leading) {
                        Button("Kopieren") {
                            guard let n = w.wrappedValue.segments.firstIndex(where: { $0.uid == s.uid }) else { return }
                            var copy = s
                            copy.uid = UUID()
                            w.wrappedValue.segments.insert(copy, at: n + 1)
                        }.tint(.blue)
                    }
            }
            .onDelete { w.wrappedValue.segments.remove(atOffsets: $0) }
            .onMove { w.wrappedValue.segments.move(fromOffsets: $0, toOffset: $1) }
            Button { w.wrappedValue.segments.append(Segment()) } label: { Label("Abschnitt hinzufügen", systemImage: "plus") }
            Button { makeIntervals = true } label: { Label("Intervalle erzeugen", systemImage: "repeat") }
        } header: {
            Text("Abschnitte, \(clock(estimateSeconds(w.wrappedValue))), \(number(w.wrappedValue.segments.reduce(0) { $0 + segmentDistance($1) }, 2)) km")
        }
    }

    private func segmentBinding(_ w: Binding<Workout>, _ s: Segment) -> Binding<Segment> {
        Binding(get: { w.wrappedValue.segments.first { $0.uid == s.uid } ?? s },
                set: { new in if let n = w.wrappedValue.segments.firstIndex(where: { $0.uid == s.uid }) { w.wrappedValue.segments[n] = new } })
    }
}

struct ItemEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var item: Item
    @State private var replace = false
    @State private var detail: Int?

    var body: some View {
        Form {
            Section {
                ForEach(Array(item.sets.enumerated()), id: \.offset) { n, _ in
                    SetRow(set: set(n), number: n + 1, unit: item.unit) { detail = n }
                }
                .onDelete { item.sets.remove(atOffsets: $0) }
                Button { item.sets.append(item.sets.last ?? SetSpec()) } label: { Label("Satz hinzufügen", systemImage: "plus") }
            } header: {
                Text("Sätze: Anzahl, Gewicht (\(item.unit)), Pause")
            } footer: {
                Text("Die drei Punkte öffnen Satzart, RPE, RIR, Tempo, Haltezeit und Dauer. Zum Löschen nach links wischen.")
            }
            Section {
                Button("Aufwärmsätze ergänzen") { addWarmup() }.disabled(work == nil)
                Button("Dropsätze ergänzen") {
                    if let last = item.sets.last(where: { $0.type != .warmup }) { item.sets += dropSets(after: last, unit: item.unit) }
                }.disabled(work == nil)
                Button("Ersten Arbeitssatz auf alle übertragen") { copyFirst() }.disabled(work == nil)
            }
            ProgressionSection(rule: $item.progression, unit: item.unit)
            Section("Mehr") {
                Picker("Einheit", selection: $item.unit) { Text("kg").tag("kg"); Text("lb").tag("lb") }
                TextField("Ziel, zum Beispiel 100 kg für 5 Wiederholungen", text: $item.goal, axis: .vertical)
                TextField("Notizen", text: $item.notes, axis: .vertical)
                Button("Übung ersetzen") { replace = true }
                NavigationLink("Übung ansehen") { ExerciseDetail(id: item.exerciseId) }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(model.exercise(item.exerciseId).name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { KeyboardDone() }
        .sheet(isPresented: $replace) {
            ExercisePicker(multiple: false, muscle: model.exercise(item.exerciseId).muscle) { chosen in
                if let e = chosen.first { item.exerciseId = e.id }
            }
        }
        .sheet(isPresented: Binding(get: { detail != nil }, set: { if !$0 { detail = nil } })) {
            if let n = detail { SetSheet(set: set(n), unit: item.unit) }
        }
    }

    private var work: SetSpec? { item.sets.first { $0.type == .work } }

    private func set(_ n: Int) -> Binding<SetSpec> {
        Binding(get: { item.sets.indices.contains(n) ? item.sets[n] : SetSpec() }, set: { if item.sets.indices.contains(n) { item.sets[n] = $0 } })
    }

    private func addWarmup() {
        guard let work else { return }
        item.sets.removeAll { $0.type == .warmup }
        item.sets.insert(contentsOf: warmupSets(for: work, unit: item.unit), at: 0)
    }

    private func copyFirst() {
        guard let work else { return }
        for n in item.sets.indices where item.sets[n].type == .work { item.sets[n] = work }
    }
}

struct SetRow: View {
    @Binding var set: SetSpec
    let number: Int
    let unit: String
    let more: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(set.type == .work ? "\(number)" : set.type.short).font(.subheadline.bold()).frame(width: 20)
                .foregroundStyle(set.type == .work ? Color.secondary : Color.accentColor)
            if set.duration > 0 {
                IntField(value: $set.duration, range: 1...36000, width: 60, label: "Sekunden")
                Text("s").foregroundStyle(.secondary)
            } else {
                IntField(value: $set.reps, width: 52, label: "Wiederholungen")
                Text("×").foregroundStyle(.secondary)
            }
            WeightField(kg: $set.weight, unit: unit, width: 72)
            Menu {
                Picker("Pause", selection: $set.rest) {
                    ForEach(restChoices, id: \.self) { Text($0 == 0 ? "keine Pause" : clock($0)).tag($0) }
                }
            } label: {
                Text(clock(set.rest)).monospacedDigit().frame(width: 52, height: 40).background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 9))
            }
            .accessibilityLabel("Pause")
            Spacer(minLength: 0)
            Button(action: more) { Image(systemName: "ellipsis.circle").font(.title3) }.buttonStyle(.borderless).accessibilityLabel("Mehr zu Satz \(number)")
        }
    }

    private var restChoices: [Int] { Array(Set([0, 15, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300, set.rest])).sorted() }
}

struct SetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var set: SetSpec
    let unit: String

    var body: some View {
        NavigationStack {
            Form {
                Picker("Satzart", selection: $set.type) { ForEach(SetKind.allCases, id: \.self) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                Section {
                    LabeledContent("Wiederholungen") { IntField(value: $set.reps, label: "Wiederholungen") }
                    LabeledContent("Gewicht (\(unit))") { WeightField(kg: $set.weight, unit: unit) }
                    TimePicker(title: "Pause danach", seconds: $set.rest, maxMinutes: 60, empty: "keine")
                }
                Section {
                    TimePicker(title: "Satz auf Zeit", seconds: $set.duration)
                    TimePicker(title: "Halten pro Wiederholung", seconds: $set.hold, maxMinutes: 10)
                    LabeledContent("Tempo") { TextField("3-1-1-0", text: $set.tempo).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation) }
                } footer: { Text("Tempo: senken, unten halten, heben, oben halten, in Sekunden.") }
                Section {
                    Picker("RPE", selection: $set.rpe) {
                        Text("keine Angabe").tag(Double?.none)
                        ForEach(Array(stride(from: 5.0, through: 10.0, by: 0.5)), id: \.self) { Text(number($0)).tag(Double?.some($0)) }
                    }
                    Picker("RIR", selection: $set.rir) {
                        Text("keine Angabe").tag(Int?.none)
                        ForEach(0...6, id: \.self) { Text("\($0)").tag(Int?.some($0)) }
                    }
                } footer: { Text("RPE 10 heißt: Mehr ging nicht. RIR ist die Zahl der Wiederholungen, die noch gegangen wären.") }
            }
            .navigationTitle("Satz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { hideKeyboard(); dismiss() } } }
        }
    }
}

struct ProgressionSection: View {
    @Binding var rule: Progression
    let unit: String
    var body: some View {
        Section {
            Picker("Steigerung", selection: $rule.type) { ForEach(ProgressionKind.allCases, id: \.self) { Text($0.title).tag($0) } }
            if rule.type == .linear || rule.type == .double {
                LabeledContent("Schritt (\(unit))") { WeightField(kg: $rule.step, unit: unit) }
            }
            if rule.type == .reps { LabeledContent("Schritt") { NumberField(value: $rule.step, digits: 0, label: "Schritt") } }
            if rule.type == .double {
                Stepper("Wiederholungen ab \(rule.min)", value: $rule.min, in: 1...max(1, rule.max))
                Stepper("Wiederholungen bis \(rule.max)", value: $rule.max, in: rule.min...100)
            }
        } footer: { Text(rule.type.explanation) }
    }
}

struct SegmentEditor: View {
    @Binding var segment: Segment
    var body: some View {
        Form {
            Section {
                Picker("Art", selection: $segment.kind) { ForEach(SegmentKind.allCases, id: \.self) { Text($0.title).tag($0) } }
                TimePicker(title: "Dauer", seconds: $segment.duration, maxMinutes: 600, empty: "nach Strecke")
                LabeledContent("Distanz (km)") { NumberField(value: $segment.distance, label: "Distanz") }
                LabeledContent("Tempo (km/h)") { NumberField(value: $segment.speed, digits: 1, label: "Tempo") }
                LabeledContent("Pace", value: paceText(segment.speed))
            } footer: { Text("Ohne Dauer rechnet die App mit Distanz und Tempo. Fehlt beides, bleibt der Abschnitt offen, bis du weiter tippst.") }
            Section {
                LabeledContent("Steigung (%)") { NumberField(value: $segment.incline, digits: 1, label: "Steigung") }
                LabeledContent("Widerstand") { IntField(value: $segment.resistance, range: 0...100, label: "Widerstand") }
                LabeledContent("Zielpuls") { IntField(value: $segment.heartRate, range: 0...250, label: "Zielpuls") }
                Picker("Pulszone", selection: $segment.zone) {
                    Text("keine").tag(0)
                    ForEach(1...5, id: \.self) { Text("Zone \($0)").tag($0) }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(segment.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { KeyboardDone() }
    }
}

struct IntervalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let done: ([Segment]) -> Void
    @State private var warmup = 300
    @State private var work = 60
    @State private var rest = 60
    @State private var rounds = 8
    @State private var cooldown = 300
    @State private var fast = 0.0
    @State private var slow = 0.0

    var body: some View {
        let parts = intervals(warmup: warmup, work: max(5, work), rest: rest, rounds: rounds, cooldown: cooldown, workSpeed: fast, restSpeed: slow)
        NavigationStack {
            Form {
                Section {
                    TimePicker(title: "Aufwärmen", seconds: $warmup, maxMinutes: 60)
                    TimePicker(title: "Belastung", seconds: $work, maxMinutes: 60)
                    TimePicker(title: "Erholung", seconds: $rest, maxMinutes: 60)
                    Stepper("\(rounds) Runden", value: $rounds, in: 1...60)
                    TimePicker(title: "Cooldown", seconds: $cooldown, maxMinutes: 60)
                }
                Section {
                    LabeledContent("Schnell (km/h)") { NumberField(value: $fast, digits: 1, label: "Schnell") }
                    LabeledContent("Locker (km/h)") { NumberField(value: $slow, digits: 1, label: "Locker") }
                } footer: { Text("Zusammen \(clock(parts.reduce(0) { $0 + segmentSeconds($1) })). Die bisherigen Abschnitte werden ersetzt.") }
            }
            .navigationTitle("Intervalle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Erzeugen") { done(parts); dismiss() } }
                KeyboardDone()
            }
        }
    }
}
