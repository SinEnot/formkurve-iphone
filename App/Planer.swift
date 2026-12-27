import SwiftUI

struct PlannerView: View {
    @Environment(AppModel.self) private var model
    @State private var monday = Tag.today.monday
    @State private var add: Tag?
    @State private var move: ScheduleEntry?
    @State private var plans = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button { monday = monday + -7 } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Vorige Woche")
                        Spacer()
                        VStack {
                            Text("\(monday.short) – \((monday + 6).short)").font(.headline)
                            if monday != Tag.today.monday { Button("Heute") { monday = Tag.today.monday }.font(.caption) }
                        }
                        Spacer()
                        Button { monday = monday + 7 } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Nächste Woche")
                    }
                    .buttonStyle(.borderless)
                }
                ForEach(0..<7, id: \.self) { n in day(monday + n) }
            }
            .navigationTitle("Planer")
            .toolbar { ToolbarItem(placement: .primaryAction) { Button("Trainingsplan") { plans = true } } }
            .sheet(isPresented: Binding(get: { add != nil }, set: { if !$0 { add = nil } })) { if let add { ScheduleSheet(day: add) } }
            .sheet(item: $move) { MoveSheet(entry: $0) }
            .sheet(isPresented: $plans) { PlanSheet { monday = $0.monday } }
        }
    }

    private func day(_ day: Tag) -> some View {
        let entries = model.library.schedule.filter { $0.date == day.text }
        return Section {
            ForEach(entries) { row($0) }
            Button { add = day } label: { Label("Eintragen", systemImage: "plus").font(.subheadline) }
        } header: {
            Text(day.relative).foregroundStyle(day == .today ? Color.accentColor : Color.secondary)
        }
    }

    private func row(_ e: ScheduleEntry) -> some View {
        let w = model.workout(e.workoutId)
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(w?.name ?? "Ruhetag").strikethrough(e.status == "skipped")
                if let w { Text(workoutFacts(w) + (e.loadPercent < 100 ? ", Deload \(e.loadPercent) %" : "")).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if e.status == "done" { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
            Menu {
                if let w, e.status == "planned" { Button("Starten", systemImage: "play") { model.start(w, entry: e) } }
                if e.status != "done" { Button("Als erledigt markieren", systemImage: "checkmark") { status(e, "done") } }
                if e.status != "skipped" { Button("Auslassen", systemImage: "forward") { status(e, "skipped") } }
                if e.status != "planned" { Button("Als geplant markieren", systemImage: "arrow.uturn.backward") { status(e, "planned") } }
                Button("Verschieben", systemImage: "calendar") { move = e }
                Button("Löschen", systemImage: "trash", role: .destructive) { model.change { $0.schedule.removeAll { $0.id == e.id } } }
                if !e.series.isEmpty {
                    Button("Diesen und alle folgenden der Reihe löschen", systemImage: "trash", role: .destructive) {
                        model.change { $0.schedule.removeAll { $0.series == e.series && $0.date >= e.date && $0.status == "planned" } }
                    }
                }
            } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            .accessibilityLabel("Mehr")
        }
    }

    private func status(_ e: ScheduleEntry, _ new: String) {
        model.change { l in if let n = l.schedule.firstIndex(where: { $0.id == e.id }) { l.schedule[n].status = new } }
    }
}

struct ScheduleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var workoutId: String
    @State private var weeks = 1

    init(day: Tag, workoutId: String = "") {
        _date = State(initialValue: day.date)
        _workoutId = State(initialValue: workoutId)
    }

    var body: some View {
        let own = model.library.workouts.filter { $0.key == nil }, templates = model.library.workouts.filter { $0.key != nil }
        NavigationStack {
            Form {
                DatePicker("Tag", selection: $date, displayedComponents: .date)
                Picker("Training", selection: $workoutId) {
                    Text("Ruhetag").tag("")
                    ForEach(own + templates) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.navigationLink)
                Stepper(weeks == 1 ? "Nur einmal" : "Jede Woche, \(weeks) Wochen lang", value: $weeks, in: 1...52)
            }
            .navigationTitle("Einplanen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Eintragen") { save() } }
            }
        }
    }

    private func save() {
        let start = Tag(date), series = weeks > 1 ? UUID().uuidString : ""
        model.change { l in
            for n in 0..<weeks { l.schedule.append(ScheduleEntry(date: (start + n * 7).text, workoutId: workoutId.isEmpty ? nil : workoutId, series: series)) }
        }
        dismiss()
    }
}

struct MoveSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let entry: ScheduleEntry
    @State private var date = Date()
    var body: some View {
        NavigationStack {
            DatePicker("Neuer Tag", selection: $date, displayedComponents: .date).datePickerStyle(.graphical).padding()
                .navigationTitle("Verschieben")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Verschieben") {
                            model.change { l in if let n = l.schedule.firstIndex(where: { $0.id == entry.id }) { l.schedule[n].date = Tag(date).text } }
                            dismiss()
                        }
                    }
                }
        }
        .onAppear { date = Tag(entry.date)?.date ?? Date() }
    }
}

struct PlanSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: (Tag) -> Void
    @State private var selected = ""
    @State private var date = (Tag.today.weekday == 0 ? Tag.today : Tag.today.monday + 7).date
    @State private var replace = true

    var body: some View {
        NavigationStack {
            Form {
                ForEach(model.inhalt.plans) { plan in
                    Section {
                        Button { selected = plan.id } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(plan.name).font(.headline)
                                    Text("\(plan.weeks) Wochen" + (plan.deloadEvery > 0 ? ", Deload alle \(plan.deloadEvery) Wochen" : "")).font(.caption).foregroundStyle(.secondary)
                                    ForEach(plan.days, id: \.weekday) { d in
                                        Text("\(String(Tag.weekdays[d.weekday].prefix(2))): \(d.workout.isEmpty ? "Ruhetag" : name(d.workout))").font(.subheadline)
                                    }
                                }
                                Spacer()
                                Image(systemName: selected == plan.id ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.accentColor)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section {
                    DatePicker("Beginn", selection: $date, displayedComponents: .date)
                    Toggle("Offene Termine in dieser Zeit ersetzen", isOn: $replace)
                }
            }
            .navigationTitle("Trainingsplan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Eintragen") { save() }.disabled(selected.isEmpty) }
            }
        }
    }

    private func name(_ key: String) -> String { model.library.workouts.first { $0.key == key }?.name ?? key }

    private func save() {
        guard let plan = model.inhalt.plans.first(where: { $0.id == selected }) else { return }
        let start = Tag(date), end = (start.monday + (plan.weeks * 7 - 1)).text
        // Pläne nennen den Schlüssel der Vorlage, der Kalender ihre Kennung.
        let ids = Dictionary(model.library.workouts.compactMap { w in w.key.map { ($0, w.id) } }, uniquingKeysWith: { a, _ in a })
        let entries = planEntries(plan, from: start).map { e -> ScheduleEntry in
            var e = e
            e.workoutId = e.workoutId.flatMap { ids[$0] }
            return e
        }
        model.change { l in
            if replace { l.schedule.removeAll { $0.status == "planned" && $0.date >= start.text && $0.date <= end } }
            l.schedule += entries
        }
        done(start)
        dismiss()
    }
}
