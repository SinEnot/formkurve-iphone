import SwiftUI

struct ExerciseFilter {
    var search = "", muscle = "", equipment = ""
    func apply(_ list: [Exercise]) -> [Exercise] {
        let words = search.lowercased().split(separator: " ")
        return list.filter { e in
            let text = "\(e.name) \(Katalog.muscles[e.muscle] ?? "") \(Katalog.equipment[e.equipment] ?? "")".lowercased()
            return (muscle.isEmpty || e.muscle == muscle || e.secondaryMuscles.contains(muscle)) && (equipment.isEmpty || e.equipment == equipment) && words.allSatisfy { text.contains($0) }
        }
    }
}

struct FilterBar: View {
    @Binding var filter: ExerciseFilter
    var body: some View {
        HStack {
            KatalogPicker(title: "Muskel", list: Katalog.muscles, selection: $filter.muscle, all: "Alle Muskeln").labelsHidden()
            Spacer()
            KatalogPicker(title: "Gerät", list: Katalog.equipment, selection: $filter.equipment, all: "Alle Geräte").labelsHidden()
        }
    }
}

struct ExerciseRow: View {
    let exercise: Exercise
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(exercise.name)
            Text("\(Katalog.muscles[exercise.muscle] ?? ""), \(Katalog.equipment[exercise.equipment] ?? "")").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ExerciseList: View {
    @Environment(AppModel.self) private var model
    @State private var filter = ExerciseFilter()
    @State private var create = false

    var body: some View {
        let list = filter.apply(model.exercises)
        List {
            Section { FilterBar(filter: $filter) }
            Section("\(list.count) Übungen") {
                ForEach(list) { e in NavigationLink { ExerciseDetail(id: e.id) } label: { ExerciseRow(exercise: e) } }
            }
        }
        .searchable(text: $filter.search, prompt: "Name, Muskel oder Gerät")
        .navigationTitle("Übungen")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Eigene Übung", systemImage: "plus") { create = true } } }
        .sheet(isPresented: $create) { ExerciseForm(exercise: Exercise(name: "")) }
    }
}

struct ExerciseDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var edit = false
    @State private var confirm = false

    var body: some View {
        let e = model.exercise(id)
        List {
            Section {
                Movement(exercise: e).frame(height: 210)
                HStack { Chip(text: Katalog.muscles[e.muscle] ?? "", strong: true); Chip(text: Katalog.equipment[e.equipment] ?? ""); Chip(text: Katalog.levels[String(e.level)] ?? "") }
            }
            if !e.description.isEmpty { Section("So geht’s") { Text(e.description) } }
            if !e.mistakeList.isEmpty { Section("Häufige Fehler") { ForEach(e.mistakeList, id: \.self) { Label($0, systemImage: "exclamationmark.triangle") } } }
            Section("Muskeln") {
                BodyMap(levels: levels(e)).frame(height: 200)
                if !e.secondaryMuscles.isEmpty { Text("Nebenmuskeln: " + e.secondaryMuscles.compactMap { Katalog.muscles[$0] }.joined(separator: ", ")).foregroundStyle(.secondary) }
            }
            Section("Alternativen") {
                ForEach(model.alternatives(e)) { a in NavigationLink { ExerciseDetail(id: a.id) } label: { ExerciseRow(exercise: a) } }
            }
        }
        .navigationTitle(e.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if e.key == nil && model.find(id) != nil {
                ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { edit = true } }
                ToolbarItem(placement: .secondaryAction) { Button("Löschen", systemImage: "trash", role: .destructive) { confirm = true } }
            }
        }
        .sheet(isPresented: $edit) { ExerciseForm(exercise: e) }
        .confirmationDialog("„\(e.name)“ wirklich löschen?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { dismiss(); model.remove(e) }
        } message: { Text("Dein Verlauf mit dieser Übung bleibt erhalten.") }
    }

    private func levels(_ e: Exercise) -> [String: Double] {
        var result = [e.muscle: 1.0]
        for m in e.secondaryMuscles { result[m] = 0.35 }
        return result
    }
}

struct ExerciseForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var exercise: Exercise

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $exercise.name)
                KatalogPicker(title: "Hauptmuskel", list: Katalog.muscles, selection: $exercise.muscle)
                KatalogPicker(title: "Gerät", list: Katalog.equipment, selection: $exercise.equipment)
                KatalogPicker(title: "Niveau", list: Katalog.levels, selection: Binding(get: { String(exercise.level) }, set: { exercise.level = Int($0) ?? 1 }))
                Toggle("Auf Zeit statt Wiederholungen", isOn: $exercise.timed)
                Section("Nebenmuskeln") {
                    ForEach(Katalog.muscles.keys.filter { $0 != exercise.muscle }, id: \.self) { m in
                        Toggle(Katalog.muscles[m] ?? m, isOn: Binding(get: { exercise.secondaryMuscles.contains(m) }, set: { on in
                            let rest = exercise.secondaryMuscles.filter { $0 != m }
                            exercise.secondary = (on ? rest + [m] : rest).joined(separator: ",")
                        }))
                    }
                }
                Section("Ausführung") { TextField("So geht die Übung", text: $exercise.description, axis: .vertical).lineLimit(3...8) }
                Section { TextField("Ein Fehler pro Zeile", text: $exercise.mistakes, axis: .vertical).lineLimit(2...6) } header: { Text("Häufige Fehler") }
            }
            .navigationTitle(model.find(exercise.id) == nil ? "Eigene Übung" : "Übung bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        exercise.name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        exercise.secondary = exercise.secondaryMuscles.filter { $0 != exercise.muscle }.joined(separator: ",")
                        if exercise.pattern.isEmpty { exercise.pattern = model.exercises.first { $0.muscle == exercise.muscle }?.pattern ?? "squat" }
                        model.save(exercise)
                        dismiss()
                    }
                    .disabled(exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct ExercisePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let multiple: Bool
    let done: ([Exercise]) -> Void
    @State private var filter = ExerciseFilter()
    @State private var chosen: [Exercise] = []

    init(multiple: Bool, muscle: String = "", done: @escaping ([Exercise]) -> Void) {
        self.multiple = multiple
        self.done = done
        _filter = State(initialValue: ExerciseFilter(muscle: muscle))
    }

    var body: some View {
        NavigationStack {
            List {
                Section { FilterBar(filter: $filter) }
                ForEach(filter.apply(model.exercises)) { e in
                    Button { pick(e) } label: {
                        HStack {
                            ExerciseRow(exercise: e)
                            Spacer()
                            if chosen.contains(where: { $0.id == e.id }) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $filter.search, prompt: "Name, Muskel oder Gerät")
            .navigationTitle(multiple ? "Übungen wählen" : "Übung wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            // Unten statt oben, weil iOS die obere Leiste beim Suchen ausblendet.
            .safeAreaInset(edge: .bottom) {
                if !chosen.isEmpty {
                    Button(chosen.count == 1 ? "1 Übung hinzufügen" : "\(chosen.count) Übungen hinzufügen") { done(chosen); dismiss() }
                        .buttonStyle(BigButton()).padding(12).background(.regularMaterial)
                }
            }
        }
    }

    private func pick(_ e: Exercise) {
        if !multiple { done([e]); dismiss(); return }
        if let n = chosen.firstIndex(where: { $0.id == e.id }) { chosen.remove(at: n) } else { chosen.append(e) }
    }
}
