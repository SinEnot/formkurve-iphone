import Charts
import SwiftUI

struct ProgressPage: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0
    @State private var days = 90

    var body: some View {
        NavigationStack {
            List {
                Picker("Bereich", selection: $tab) {
                    Text("Kraft").tag(0)
                    Text("Umfang").tag(1)
                    Text("Körper").tag(2)
                    Text("Rekorde").tag(3)
                    Text("Verlauf").tag(4)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                switch tab {
                case 0: StrengthProgress(days: $days)
                case 1: VolumeProgress()
                case 2: BodyProgress(days: $days)
                case 3: Section { RecordList() }
                default: Section { HistoryList() }
                }
            }
            .navigationTitle("Fortschritt")
        }
    }
}

struct RangePicker: View {
    @Binding var days: Int
    var body: some View {
        Picker("Zeitraum", selection: $days) {
            Text("30 Tage").tag(30)
            Text("90 Tage").tag(90)
            Text("1 Jahr").tag(365)
            Text("Alles").tag(36500)
        }
    }
}

struct LinePlot: View {
    let points: [Point]
    let format: (Double) -> String
    var color = Color.accentColor

    var body: some View {
        if points.isEmpty {
            Text("Noch keine Daten in diesem Zeitraum.").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let last = points.last { Text("Zuletzt \(format(last.value))").font(.subheadline.bold()) }
                Chart(points) { p in
                    LineMark(x: .value("Tag", p.day.date), y: .value("Wert", p.value)).foregroundStyle(color)
                    PointMark(x: .value("Tag", p.day.date), y: .value("Wert", p.value)).foregroundStyle(color).symbolSize(30)
                }
                .chartYScale(domain: domain)
                .chartYAxis {
                    AxisMarks { mark in
                        AxisGridLine()
                        AxisValueLabel { if let v = mark.as(Double.self) { Text(format(v)) } }
                    }
                }
                .frame(height: 190)
            }
        }
    }

    private var domain: ClosedRange<Double> {
        let low = points.map(\.value).min() ?? 0, high = points.map(\.value).max() ?? 1
        let pad = max((high - low) * 0.15, high * 0.03, 0.5)
        return max(0, low - pad)...(high + pad)
    }
}

struct StrengthProgress: View {
    @Environment(AppModel.self) private var model
    @Binding var days: Int
    @State private var chosen = ""

    var body: some View {
        let sessions = model.library.sessions
        let used = counts(sessions)
        let id = used.contains { $0.0 == chosen } ? chosen : used.first?.0 ?? ""
        if used.isEmpty {
            Text("Noch kein Krafttraining gespeichert. Nach deinem ersten Training erscheinen hier deine Kurven.").foregroundStyle(.secondary)
        } else {
            Section {
                Picker("Übung", selection: Binding(get: { id }, set: { chosen = $0 })) {
                    ForEach(used, id: \.0) { Text(model.exercise($0.0).name).tag($0.0) }
                }
                .pickerStyle(.navigationLink)
                RangePicker(days: $days)
            }
            ForEach(Metric.allCases, id: \.self) { m in
                let points = Statistik.series(sessions, id, m, from: Tag.today + -(days - 1), to: Tag.today)
                if !points.isEmpty { Section(m.title) { LinePlot(points: points, format: { metricText(m, $0, model) }) } }
            }
        }
    }

    private func counts(_ sessions: [Session]) -> [(String, Int)] {
        var result: [String: Int] = [:]
        for s in sessions { for x in s.sets { result[x.exerciseId, default: 0] += 1 } }
        return result.map { ($0.key, $0.value) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }
}

struct VolumeProgress: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        bars("Trainings pro Woche", .count, .accentColor) { number($0, 0) }
        bars("Minuten pro Woche", .minutes, .blue) { number($0, 0) }
        bars("Bewegtes Gewicht pro Woche (\(model.unit))", .volume, .accentColor) { number(fromKg($0, model.unit), 0) }
        bars("Kilometer pro Woche", .distance, .green) { number($0) }
        Section("Muskeln, letzte 30 Tage") {
            let sets = Statistik.muscleSets(model.library.sessions, from: Tag.today + -29, exercise: model.find)
            let top = max(1, sets.values.max() ?? 1)
            BodyMap(levels: sets.mapValues { $0 / top }).frame(height: 200)
            ForEach(sets.sorted { ($1.value, $0.key) < ($0.value, $1.key) }, id: \.key) { m in
                LabeledContent(Katalog.muscles[m.key] ?? "", value: "\(number(m.value)) Sätze")
            }
        }
    }

    private func bars(_ title: String, _ total: Statistik.Total, _ color: Color, _ format: @escaping (Double) -> String) -> some View {
        let points = Statistik.weekly(model.library.sessions, total, weeks: 12)
        let top = max(4, (points.map(\.value).max() ?? 0) * 1.1)
        return Section(title) {
            Chart(points) { p in
                BarMark(x: .value("Woche", p.day.short), y: .value(title, p.value)).foregroundStyle(p.day == Tag.today.monday ? color : color.opacity(0.55)).cornerRadius(4)
            }
            .chartYScale(domain: 0...top)
            .chartXAxis { AxisMarks(values: points.enumerated().filter { $0.offset % 3 == 1 }.map(\.element.day.short)) { _ in AxisValueLabel() } }
            .chartYAxis {
                AxisMarks { mark in
                    AxisGridLine()
                    AxisValueLabel { if let v = mark.as(Double.self) { Text(format(v)) } }
                }
            }
            .frame(height: 160)
        }
    }
}

struct BodyProgress: View {
    @Environment(AppModel.self) private var model
    @Binding var days: Int
    @State private var add = false

    var body: some View {
        let from = Tag.today + -(days - 1)
        let points = model.library.weights.compactMap { w -> Point? in Tag(w.date).flatMap { $0 >= from ? Point(day: $0, value: w.kg) : nil } }
        Section {
            RangePicker(days: $days)
            Button("Gewicht eintragen") { add = true }
        }
        .sheet(isPresented: $add) { WeightSheet() }
        Section("Körpergewicht") { LinePlot(points: points, format: { model.weight($0) }, color: .blue) }
        if !model.library.weights.isEmpty {
            Section("Einträge") {
            ForEach(Array(model.library.weights.reversed().prefix(60))) { w in LabeledContent(Tag(w.date)?.long ?? w.date, value: model.weight(w.kg)) }
                .onDelete { rows in
                    let list = Array(model.library.weights.reversed().prefix(60)), dates = Set(rows.map { list[$0].date })
                    model.change { $0.weights.removeAll { dates.contains($0.date) } }
                }
            }
        }
    }
}

struct RecordList: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let list = Statistik.records(model.library.sessions)
        if list.isEmpty { Text("Deine Bestwerte erscheinen hier nach dem ersten Training.").foregroundStyle(.secondary) }
        ForEach(list) { r in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(model.exercise(r.exerciseId).name)
                    Spacer()
                    Text(r.weight > 0 ? model.weight(r.weight) : r.duration > 0 ? clock(r.duration) : "\(r.reps) Wdh.").bold()
                }
                HStack {
                    Text(r.day.long)
                    Spacer()
                    if r.oneRm > 0 { Text("1RM etwa \(model.weight(r.oneRm))") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct HistoryList: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.library.sessions.isEmpty { Text("Noch kein Training gespeichert.").foregroundStyle(.secondary) }
        ForEach(Array(model.library.sessions.sorted { $0.startedAt > $1.startedAt })) { s in
            NavigationLink { SessionDetail(id: s.id) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.name)
                    Text(facts(s)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func facts(_ s: Session) -> String {
        var parts = [s.day.relative, clock(s.duration)]
        if !s.sets.isEmpty { parts.append("\(s.sets.count) Sätze") }
        if s.volume > 0 { parts.append(model.weight(s.volume, 0)) }
        if s.distance > 0 { parts.append("\(number(s.distance, 2)) km") }
        return parts.joined(separator: ", ")
    }
}

struct SessionDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var confirm = false

    var body: some View {
        if let s = model.library.sessions.first(where: { $0.id == id }) {
            List {
                Section {
                    LabeledContent("Datum", value: s.day.long)
                    LabeledContent("Beginn", value: String(s.startedAt.dropFirst(11).prefix(5)))
                    LabeledContent("Dauer", value: clock(s.duration))
                    if s.volume > 0 { LabeledContent("Bewegtes Gewicht", value: model.weight(s.volume, 0)) }
                    if s.distance > 0 {
                        LabeledContent("Distanz", value: "\(number(s.distance, 2)) km")
                        if s.duration > 0 { LabeledContent("Pace", value: paceText(s.distance / Double(s.duration) * 3600)) }
                    }
                    if s.heartRate > 0 { LabeledContent("Durchschnittspuls", value: "\(s.heartRate)") }
                    if !s.notes.isEmpty { Text(s.notes) }
                }
                ForEach(blocks(s), id: \.0) { _, exercise, sets in
                    Section(model.exercise(exercise).name) {
                        ForEach(Array(sets.enumerated()), id: \.offset) { n, x in
                            LabeledContent(x.type == .work ? "Satz \(n + 1)" : x.type.title, value: resultText(x, model.unit) + (x.rpe.map { ", RPE \(number($0))" } ?? ""))
                        }
                    }
                }
                Section { Button("Training löschen", role: .destructive) { confirm = true } }
            }
            .navigationTitle(s.name)
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Dieses Training wirklich löschen?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { dismiss(); model.change { $0.sessions.removeAll { $0.id == id } } }
            } message: { Text("Das ändert auch deine Statistik und Rekorde.") }
        }
    }

    private func blocks(_ s: Session) -> [(Int, String, [SetResult])] {
        Dictionary(grouping: s.sets, by: \.itemPosition).sorted { $0.key < $1.key }.map { ($0.key, $0.value[0].exerciseId, $0.value.sorted { $0.position < $1.position }) }
    }
}
