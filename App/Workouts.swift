import SwiftUI

struct WorkoutsView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0
    @State private var search = ""
    @State private var path: [Route] = []

    enum Route: Hashable { case detail(String), edit(String) }

    private var shown: [Workout] {
        let words = search.lowercased().split(separator: " ")
        return model.library.workouts.filter { w in
            let own = w.key == nil
            let fits = tab == 0 ? own : tab == 1 ? !own && !w.isCardio : !own && w.isCardio
            let text = (w.name + " " + w.description + " " + (Katalog.goals[w.goal] ?? "") + " " + (Katalog.categories[w.category] ?? "")).lowercased()
            return fits && words.allSatisfy { text.contains($0) }
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Picker("Auswahl", selection: $tab) {
                    Text("Meine").tag(0)
                    Text("Kraft").tag(1)
                    Text("Ausdauer").tag(2)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                if shown.isEmpty { empty }
                ForEach(groups, id: \.0) { name, workouts in
                    Section(name) {
                        ForEach(workouts) { w in
                            NavigationLink(value: Route.detail(w.id)) { WorkoutRow(workout: w) }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Workout suchen")
            .navigationTitle("Training")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Kraft-Workout", systemImage: "dumbbell") { create("strength") }
                        Button("Ausdauer-Workout", systemImage: "figure.run") { create("cardio") }
                    } label: { Label("Neu", systemImage: "plus") }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .detail(let id): WorkoutDetail(id: id, path: $path)
                case .edit(let id): EditorView(id: id)
                }
            }
        }
    }

    private var groups: [(String, [Workout])] {
        if tab == 0 { return shown.isEmpty ? [] : [("Meine Workouts", shown)] }
        return Katalog.categories.entries.compactMap { key, title in
            let list = shown.filter { $0.category == key }
            return list.isEmpty ? nil : (title, list)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(search.isEmpty && tab == 0 ? "Noch kein eigenes Workout" : "Nichts gefunden").font(.headline)
            if search.isEmpty && tab == 0 {
                Text("Lege oben mit + eins an, kopiere eine Vorlage oder übernimm deine Workouts vom PC unter „Mehr“.").foregroundStyle(.secondary)
            }
        }
    }

    private func create(_ kind: String) {
        var w = Workout(name: kind == "cardio" ? "Neues Ausdauer-Workout" : "Neues Workout", kind: kind)
        let names = Set(model.library.workouts.map(\.name)), base = w.name
        var n = 2
        while names.contains(w.name) { w.name = "\(base) \(n)"; n += 1 }
        if kind == "cardio" {
            (w.activity, w.goal, w.category, w.location) = ("run", "cardio", "base", "anywhere")
            w.segments = [Segment(.warmup, 300), Segment(.steady, 1200), Segment(.cooldown, 300)]
        } else {
            w.goal = "muscle"
        }
        model.save(w)
        tab = 0
        path = [.detail(w.id), .edit(w.id)]
    }
}

struct WorkoutRow: View {
    let workout: Workout
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: workout.isCardio ? "figure.run" : "dumbbell").foregroundStyle(Color.accentColor).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.name)
                Text(workoutFacts(workout)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct WorkoutDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @Binding var path: [WorkoutsView.Route]
    @State private var confirmDelete = false
    @State private var confirmReset = false
    @State private var plan = false

    var body: some View {
        if let w = model.workout(id) { content(w) } else { Text("Dieses Workout gibt es nicht mehr.") }
    }

    private func content(_ w: Workout) -> some View {
        List {
            Section {
                if !w.description.isEmpty { Text(w.description) }
                if !w.notes.isEmpty { Text(w.notes).foregroundStyle(.secondary) }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Chip(text: workoutFacts(w), strong: true)
                        Chip(text: Katalog.goals[w.goal] ?? "")
                        Chip(text: Katalog.levels[String(w.level)] ?? "")
                        Chip(text: Katalog.locations[w.location] ?? "")
                    }
                }
                Button { model.start(w) } label: { Label("Training starten", systemImage: "play.fill") }
                    .buttonStyle(BigButton())
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if w.isCardio {
                Section("Ablauf") { ForEach(w.segments) { SegmentRow(segment: $0) } }
            } else {
                Section("Übungen") {
                    ForEach(w.items) { item in
                        NavigationLink { ExerciseDetail(id: item.exerciseId) } label: { ItemRow(item: item) }
                    }
                }
            }
        }
        .navigationTitle(w.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { path.append(.edit(w.id)) } }
            ToolbarItem(placement: .secondaryAction) { Button("Kopieren", systemImage: "doc.on.doc") { path = [.detail(model.copy(w).id)] } }
            ToolbarItem(placement: .secondaryAction) { Button("Einplanen", systemImage: "calendar.badge.plus") { plan = true } }
            if let original = model.original(w), !original.sameContent(as: w) {
                ToolbarItem(placement: .secondaryAction) { Button("Auf Original zurücksetzen", systemImage: "arrow.counterclockwise") { confirmReset = true } }
            }
            if w.key == nil {
                ToolbarItem(placement: .secondaryAction) { Button("Löschen", systemImage: "trash", role: .destructive) { confirmDelete = true } }
            }
        }
        .confirmationDialog("„\(w.name)“ wirklich löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { dismiss(); model.deleteWorkout(w) }
        } message: { Text("Deine gespeicherten Trainings bleiben erhalten.") }
        .confirmationDialog("Deine Änderungen an „\(w.name)“ gehen verloren.", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Zurücksetzen", role: .destructive) { model.reset(w) }
        }
        .sheet(isPresented: $plan) { ScheduleSheet(day: .today, workoutId: w.id) }
    }
}

func setSummary(_ item: Item) -> String {
    let work = item.sets.filter { $0.type == .work }
    guard let first = work.first ?? item.sets.first else { return "Noch keine Sätze" }
    let amount = first.duration > 0 ? "\(first.duration) s" : "\(first.reps)"
    var text = "\(max(1, work.count)) × \(amount)"
    if first.weight > 0 { text += ", \(weightText(first.weight, item.unit))" }
    let warm = item.sets.filter { $0.type == .warmup }.count, drops = item.sets.filter { $0.type == .drop }.count
    if warm > 0 { text += ", \(warm) Aufwärmsätze" }
    if drops > 0 { text += ", \(drops) \(drops == 1 ? "Dropsatz" : "Dropsätze")" }
    return text
}

struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var body: some View {
        HStack(spacing: 10) {
            if item.groupId > 0 {
                RoundedRectangle(cornerRadius: 2).fill([Color.blue, .green, .purple, .orange][(item.groupId - 1) % 4]).frame(width: 4, height: 34)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(model.exercise(item.exerciseId).name)
                Text((item.groupId > 0 ? item.groupTitle + ": " : "") + setSummary(item)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct SegmentRow: View {
    @Environment(AppModel.self) private var model
    let segment: Segment
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(segmentColor(segment.kind)).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 3) {
                Text(segment.kind.title)
                Text(model.segmentText(segment)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
