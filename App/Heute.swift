import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var askWeight = false

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = hour < 11 ? "Guten Morgen" : hour < 18 ? "Hallo" : "Guten Abend"
        let name = model.library.settings.name
        return name.isEmpty ? hello : "\(hello), \(name)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if model.live != nil { RunningCard() }
                    TodayCard()
                    GoalCard()
                    WeekCard()
                    MuscleCard()
                    weightCard
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(greeting)
        }
        .sheet(isPresented: $askWeight) { WeightSheet() }
    }

    private var weightCard: some View {
        Card(title: "Körpergewicht") {
            HStack {
                if let last = model.library.weights.last {
                    Text(model.weight(last.kg)).font(.title2.bold())
                    Text(Tag(last.date)?.relative ?? "").foregroundStyle(.secondary)
                } else {
                    Text("Noch kein Eintrag").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Eintragen") { askWeight = true }.buttonStyle(.bordered)
            }
        }
    }
}

struct RunningCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { model.showLive = true } label: {
            HStack {
                Image(systemName: "timer")
                VStack(alignment: .leading) {
                    Text("Laufendes Training").font(.headline)
                    Text(model.live?.workout.name ?? "").font(.subheadline)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct TodayCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let today = Tag.today.text
        let entries = model.library.schedule.filter { $0.date == today }
        let next = model.library.schedule.filter { $0.date > today && $0.status == "planned" && $0.workoutId != nil }.min { $0.date < $1.date }
        Card(title: "\(Tag.today.weekdayName), \(Tag.today.short)") {
            ForEach(entries) { row($0) }
            if entries.isEmpty {
                Text("Für heute ist nichts geplant. Wähle unter „Training“ ein Workout oder trage im Planer einen Plan ein.").foregroundStyle(.secondary)
                if let last = lastWorkout {
                    Button { model.start(last) } label: { Label("\(last.name) starten", systemImage: "play.fill").lineLimit(1) }.buttonStyle(BigButton())
                }
            }
            if let next, let w = model.workout(next.workoutId) {
                Text("Danach: \(w.name), \(Tag(next.date)?.relative ?? "")").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var lastWorkout: Workout? {
        model.library.sessions.reversed().lazy.compactMap { model.workout($0.workoutId) }.first
    }

    @ViewBuilder private func row(_ entry: ScheduleEntry) -> some View {
        if let w = model.workout(entry.workoutId) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(w.name).font(.title3.bold())
                    Spacer()
                    if entry.status == "done" { Label("Erledigt", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    if entry.loadPercent < 100 { Chip(text: "Deload \(entry.loadPercent) %") }
                }
                if entry.status == "planned" {
                    Text(workoutFacts(w)).font(.subheadline).foregroundStyle(.secondary)
                    Button { model.start(w, entry: entry) } label: { Label("Training starten", systemImage: "play.fill") }.buttonStyle(BigButton())
                }
            }
        } else {
            Label("Ruhetag. Erholung gehört zum Training.", systemImage: "bed.double")
        }
    }
}

func workoutFacts(_ w: Workout) -> String {
    let minutes = Int((Double(estimateSeconds(w)) / 60).rounded(.up))
    if w.isCardio { return "\(Katalog.activities[w.activity] ?? "Ausdauer"), " + (minutes > 0 ? "\(minutes) min" : "offenes Ende") }
    return "\(w.items.count) \(w.items.count == 1 ? "Übung" : "Übungen"), etwa \(minutes) min"
}

struct GoalCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let monday = Tag.today.monday
        let days = Set(model.library.sessions.filter { $0.day >= monday }.map(\.day))
        let count = model.library.sessions.filter { $0.day >= monday }.count
        let goal = model.library.settings.weeklyGoal
        Card(title: "Wochenziel") {
            HStack(spacing: 20) {
                RingView(share: Double(count) / Double(goal))
                    .frame(width: 92, height: 92)
                    .overlay { Text("\(count)/\(goal)").font(.title2.bold()) }
                VStack(alignment: .leading, spacing: 4) {
                    let weeks = Statistik.streak(model.library.sessions)
                    Text("\(weeks)").font(.largeTitle.bold())
                    Text(weeks == 1 ? "Woche in Folge" : "Wochen in Folge").foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { n in
                    let done = days.contains(monday + n)
                    Text(Tag.weekdays[n].prefix(2)).font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .foregroundStyle(done ? Color.white : Color.secondary)
                        .background(done ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
                }
            }
        }
    }
}

struct WeekCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let week = model.library.sessions.filter { $0.day >= Tag.today.monday }
        let minutes = week.reduce(0) { $0 + $1.duration } / 60
        Card(title: "Diese Woche") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14) {
                tile("\(week.count)", "Trainings")
                tile(minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min", "Trainingszeit")
                tile(model.weight(week.reduce(0) { $0 + $1.volume }, 0), "Bewegtes Gewicht")
                tile("\(number(week.reduce(0) { $0 + $1.distance })) km", "Distanz")
            }
        }
    }
    private func tile(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct MuscleCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let sets = Statistik.muscleSets(model.library.sessions, from: Tag.today + -6, exercise: model.find)
        let top = sets.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3)
        Card(title: "Muskeln, letzte 7 Tage") {
            BodyMap(levels: sets.mapValues { $0 / 12 }).frame(height: 190)
            Text(top.isEmpty ? "Noch keine Sätze in dieser Zeit." : "Meiste Sätze: " + top.map { "\(Katalog.muscles[$0.key] ?? "") \(number($0.value))" }.joined(separator: ", "))
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct WeightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kg = 75.0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Datum", selection: $date, in: ...Date(), displayedComponents: .date)
                LabeledContent("Gewicht (\(model.unit))") { WeightField(kg: $kg, unit: model.unit, width: 100) }
            }
            .navigationTitle("Körpergewicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Speichern") { save() }.disabled(kg < 20 || kg > 500) }
            }
        }
        .presentationDetents([.medium])
        .onAppear { if let last = model.library.weights.last { kg = last.kg } }
    }

    private func save() {
        let day = Tag(date).text
        model.change { l in
            l.weights.removeAll { $0.date == day }
            l.weights.append(WeightEntry(date: day, kg: kg))
            l.weights.sort { $0.date < $1.date }
        }
        dismiss()
    }
}
