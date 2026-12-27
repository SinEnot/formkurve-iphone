import SwiftUI
import UIKit

struct LiveView: View {
    @Environment(AppModel.self) private var model
    @State private var finish = false
    @State private var discard = false
    @State private var records: [NewRecord]?

    var body: some View {
        NavigationStack {
            Group {
                if let live = model.live {
                    if live.workout.isCardio { CardioLive(live: live) } else { StrengthLive(live: live) }
                } else {
                    DoneView(records: records ?? [])
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if let live = model.live { header(live) } }
        }
        .sheet(isPresented: $finish) { if let live = model.live { FinishSheet(live: live) { new in records = new; finish = false } } }
        .noticeAlert(model, when: model.showLive)
        .confirmationDialog("Training wirklich verwerfen?", isPresented: $discard, titleVisibility: .visible) {
            Button("Verwerfen", role: .destructive) { model.discardLive() }
        } message: { Text("Alle Sätze dieses Trainings gehen verloren.") }
        .task {
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ToolbarContentBuilder private func header(_ live: LiveTraining) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button("Minimieren", systemImage: "chevron.down") { model.showLive = false }
                Button("Verwerfen", systemImage: "trash", role: .destructive) { discard = true }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Mehr")
        }
        ToolbarItem(placement: .principal) {
            Button { model.updateLive { l in if l.watch.running { l.watch.pause(); l.rest?.pause() } else { l.watch.start(); l.rest?.resume() } } } label: {
                HStack(spacing: 8) {
                    Image(systemName: live.watch.running ? "pause.fill" : "play.fill")
                    TimelineView(.periodic(from: .now, by: 1)) { time in Text(clock(live.watch.elapsed(time.date))).font(.headline.monospacedDigit()) }
                }
            }
            .accessibilityLabel(live.watch.running ? "Training pausieren" : "Training fortsetzen")
        }
        ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { hideKeyboard(); finish = true }.bold() }
        KeyboardDone()
    }
}

// MARK: Kraft

struct StrengthLive: View {
    @Environment(AppModel.self) private var model
    let live: LiveTraining
    @State private var replace = false
    @State private var add = false
    @State private var showFigure = false

    private var n: Int { clamp(live.current, 0, max(0, live.items.count - 1)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                chips
                if live.items.indices.contains(n) { card(live.items[n]) }
            }
            .padding(.vertical, 14)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { if let rest = live.rest { RestBar(rest: rest) } }
        .sheet(isPresented: $replace) {
            ExercisePicker(multiple: false, muscle: model.exercise(live.items[n].exerciseId).muscle) { chosen in
                guard let e = chosen.first else { return }
                let before = Statistik.lastSets(model.library.sessions, e.id)
                model.updateLive { $0.replace(n, with: e.id, previous: before) }
            }
        }
        .sheet(isPresented: $add) {
            ExercisePicker(multiple: false) { chosen in
                if let e = chosen.first { model.updateLive { $0.addExercise(e, unit: model.unit) } }
            }
        }
    }

    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(live.items.enumerated()), id: \.element.uid) { k, item in
                        let done = live.live[k].allSatisfy(\.done)
                        Button { hideKeyboard(); model.updateLive { $0.current = k } } label: {
                            HStack(spacing: 5) {
                                if done { Image(systemName: "checkmark") }
                                Text(model.exercise(item.exerciseId).name)
                            }
                            .font(.subheadline.weight(.medium)).lineLimit(1)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .foregroundStyle(k == n ? Color.white : done ? Color.green : Color.primary)
                            .background(k == n ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(k)
                    }
                    Button { add = true } label: { Image(systemName: "plus").padding(10).background(Color(.secondarySystemGroupedBackground), in: Circle()) }
                        .accessibilityLabel("Übung hinzufügen")
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: n) { _, new in withAnimation { proxy.scrollTo(new, anchor: .center) } }
        }
    }

    private func card(_ item: Item) -> some View {
        let e = model.exercise(item.exerciseId)
        let last = Statistik.lastSets(model.library.sessions, item.exerciseId).filter { $0.type == .work }
        return Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.name).font(.title2.bold())
                    if item.groupId > 0 { Text(item.groupTitle).font(.subheadline.bold()).foregroundStyle(.blue) }
                    if !last.isEmpty { Text("Letztes Mal: " + last.map { resultText($0, item.unit) }.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary) }
                    if live.hints[n] == .up { Label("Heute gesteigert", systemImage: "arrow.up.right").font(.footnote.bold()).foregroundStyle(.green) }
                    if !item.notes.isEmpty { Text(item.notes).font(.footnote) }
                    if !item.goal.isEmpty { Text("Ziel: \(item.goal)").font(.footnote) }
                }
                Spacer()
                Menu {
                    Button("Übung ersetzen", systemImage: "arrow.triangle.2.circlepath") { replace = true }
                    Button(showFigure ? "Ausführung ausblenden" : "Ausführung zeigen", systemImage: "figure.strengthtraining.traditional") { showFigure.toggle() }
                } label: { Image(systemName: "ellipsis.circle").font(.title2) }
                .accessibilityLabel("Mehr zur Übung")
            }
            if showFigure {
                Movement(exercise: e).frame(height: 180)
                Text(e.description).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(Array(live.live[n].enumerated()), id: \.element.uid) { k, s in
                LiveRow(item: n, index: k, set: s, unit: item.unit, active: live.nextStep.map { $0.item == n && $0.set == k } ?? false)
            }
            Button { model.updateLive { $0.addSet(n) } } label: { Label("Satz hinzufügen", systemImage: "plus") }.buttonStyle(.bordered)
        }
        .padding(.horizontal, 16)
    }
}

func resultText(_ s: SetResult, _ unit: String) -> String {
    let amount = s.duration > 0 ? "\(s.duration) s" : "\(s.reps)"
    return s.weight > 0 ? "\(amount) × \(weightText(s.weight, unit))" : amount
}

struct LiveRow: View {
    @Environment(AppModel.self) private var model
    let item: Int, index: Int
    let set: LiveSet
    let unit: String
    let active: Bool
    @State private var hold: Countdown?

    private var hint: String {
        let t = set.target
        var parts: [String] = []
        if let rpe = t.rpe { parts.append("RPE \(number(rpe))") }
        if let rir = t.rir { parts.append("RIR \(rir)") }
        if !t.tempo.isEmpty { parts.append("Tempo \(t.tempo)") }
        if t.hold > 0 { parts.append("halten \(t.hold) s") }
        if let rpe = set.rpe { parts.append("geschafft mit RPE \(number(rpe))") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(index + 1)").font(.headline)
                    if set.target.type != .work { Text(set.target.type == .warmup ? "Warm" : "Drop").font(.caption2).foregroundStyle(.secondary) }
                }
                .frame(width: 38, alignment: .leading)
                if set.target.duration > 0 { timed } else {
                    IntField(value: value(\.reps), width: 58, label: "Wiederholungen")
                    Text("×").foregroundStyle(.secondary)
                }
                WeightField(kg: value(\.weight), unit: unit, width: 78)
                Text(unit).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button(action: toggle) {
                    Image(systemName: set.done ? "checkmark.circle.fill" : "circle").font(.system(size: 32)).foregroundStyle(set.done ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(set.done ? "Satz \(index + 1) erledigt, antippen zum Zurücknehmen" : "Satz \(index + 1) abhaken")
            }
            if !hint.isEmpty { Text(hint).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(10)
        .background(active ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(active ? Color.accentColor : Color(.separator), lineWidth: active ? 1.5 : 0.5) }
        .contextMenu {
            Menu("RPE eintragen") {
                ForEach(Array(stride(from: 6.0, through: 10.0, by: 0.5)), id: \.self) { v in Button(number(v)) { edit { $0.rpe = v } } }
                Button("keine Angabe") { edit { $0.rpe = nil } }
            }
            Button("Satz löschen", systemImage: "trash", role: .destructive) { model.updateLive { $0.removeSet(item, index) } }
        }
        .task(id: hold?.end) {
            guard let end = hold?.end else { return }
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            if Task.isCancelled { return }
            hold = nil
            if model.library.settings.sound { model.sound.play(.done) }
            if !set.done { toggle() }
        }
    }

    @ViewBuilder private var timed: some View {
        if let hold {
            TimelineView(.periodic(from: .now, by: 0.5)) { time in
                Button { self.hold = nil } label: { Text(clock(hold.remaining(time.date).rounded(.up))).font(.title3.bold().monospacedDigit()).frame(width: 88) }.buttonStyle(.bordered)
            }
        } else {
            IntField(value: value(\.duration), range: 0...36000, width: 54, label: "Sekunden")
            Button { hold = Countdown(seconds: Double(max(1, set.duration))) } label: { Image(systemName: "stopwatch") }
                .buttonStyle(.bordered).accessibilityLabel("Zeit starten").disabled(set.done)
        }
    }

    private func edit(_ change: (inout LiveSet) -> Void) {
        model.updateLive { l in
            guard l.live.indices.contains(item), l.live[item].indices.contains(index), l.live[item][index].uid == set.uid else { return }
            change(&l.live[item][index])
        }
    }

    private func value<T>(_ path: WritableKeyPath<LiveSet, T>) -> Binding<T> {
        Binding(get: { set[keyPath: path] }, set: { new in edit { $0[keyPath: path] = new } })
    }

    private func toggle() {
        hideKeyboard()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation { model.updateLive { $0.complete(item, index, done: !set.done) } }
    }
}

struct RestBar: View {
    @Environment(AppModel.self) private var model
    let rest: Countdown

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { time in
            let left = rest.remaining(time.date)
            VStack(spacing: 10) {
                ProgressView(value: clamp(rest.total > 0 ? left / rest.total : 0, 0, 1)).tint(.green)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Pause").font(.caption).foregroundStyle(.secondary)
                        Text(clock(left.rounded(.up))).font(.title.bold().monospacedDigit())
                    }
                    Spacer()
                    Button("−15") { change { $0.add(-15) } }.accessibilityLabel("15 Sekunden weniger")
                    Button("+15") { change { $0.add(15) } }.accessibilityLabel("15 Sekunden mehr")
                    Button { change { if $0.running { $0.pause() } else { $0.resume() } } } label: { Image(systemName: rest.running ? "pause.fill" : "play.fill") }
                        .accessibilityLabel(rest.running ? "Pausentimer anhalten" : "Pausentimer fortsetzen")
                    Button { change { $0.reset() } } label: { Image(systemName: "arrow.counterclockwise") }.accessibilityLabel("Pausentimer zurücksetzen")
                    Button { model.updateLive { $0.rest = nil } } label: { Image(systemName: "forward.end.fill") }.accessibilityLabel("Pause beenden")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(14)
            .background(.regularMaterial)
        }
    }

    private func change(_ edit: @escaping (inout Countdown) -> Void) {
        model.updateLive { l in
            guard var r = l.rest else { return }
            edit(&r)
            l.rest = r
        }
    }
}

// MARK: Ausdauer

struct CardioLive: View {
    @Environment(AppModel.self) private var model
    let live: LiveTraining

    private var segments: [Segment] { live.workout.segments }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                TimelineView(.periodic(from: .now, by: 0.25)) { time in ring(time.date) }
                if segments.indices.contains(live.segment) {
                    Text(model.segmentText(segments[live.segment])).multilineTextAlignment(.center)
                    if segments.indices.contains(live.segment + 1) {
                        let next = segments[live.segment + 1]
                        Text("Danach: \(next.kind.title), \(model.segmentText(next))").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
                HStack(spacing: 12) {
                    Button { model.updateLive { $0.jump(-1) } } label: { Label("Zurück", systemImage: "backward.end.fill").frame(maxWidth: .infinity) }.disabled(live.segment == 0)
                    Button { model.updateLive { $0.jump(1) } } label: { Label("Weiter", systemImage: "forward.end.fill").frame(maxWidth: .infinity) }.disabled(live.segment >= segments.count)
                }
                .buttonStyle(.bordered).controlSize(.large)
                Card(title: Katalog.activities[live.workout.activity] ?? "Ablauf") {
                    ForEach(Array(segments.enumerated()), id: \.element.uid) { n, s in
                        SegmentRow(segment: s).opacity(n < live.segment ? 0.4 : 1).fontWeight(n == live.segment ? .bold : .regular)
                    }
                }
            }
            .padding(16)
        }
    }

    private func ring(_ now: Date) -> some View {
        let active = segments.indices.contains(live.segment) ? segments[live.segment] : nil
        let left = live.segmentRemaining(now)
        let length = active.map { Double(segmentSeconds($0)) } ?? 0
        return RingView(share: length > 0 ? (left ?? 0) / length : 1, color: active.map { segmentColor($0.kind) } ?? .green, width: 16)
            .frame(width: 250, height: 250)
            .overlay {
                VStack(spacing: 4) {
                    Text(active?.kind.title ?? "Geschafft").font(.title3.bold())
                    Text(active == nil ? "🎉" : clock((left ?? (live.watch.elapsed(now) - live.segmentStart)).rounded(.up))).font(.system(size: 54, weight: .bold)).monospacedDigit()
                    if active != nil { Text("Abschnitt \(live.segment + 1) von \(segments.count)").foregroundStyle(.secondary) }
                }
            }
    }
}

// MARK: Abschluss

struct FinishSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let live: LiveTraining
    let saved: ([NewRecord]) -> Void
    @State private var notes = ""
    @State private var distance = 0.0
    @State private var heartRate = 0
    @State private var minutes = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Dauer (min)") { IntField(value: $minutes, range: 0...1440, label: "Dauer") }
                    if live.workout.isCardio {
                        LabeledContent("Distanz (km)") { NumberField(value: $distance, label: "Distanz") }
                        LabeledContent("Durchschnittspuls") { IntField(value: $heartRate, range: 0...250, label: "Puls") }
                    } else {
                        LabeledContent("Sätze", value: "\(live.doneSets) von \(live.totalSets)")
                        LabeledContent("Bewegtes Gewicht", value: model.weight(live.volume, 0))
                    }
                } footer: {
                    if live.workout.isCardio { Text("Die Distanz ist aus deinem Plan berechnet. Trag ein, was es wirklich war.") }
                    if !live.workout.isCardio && live.doneSets == 0 { Text("Du hast noch keinen Satz abgehakt.").foregroundStyle(.red) }
                }
                Section("Notizen") { TextField("Wie lief es?", text: $notes, axis: .vertical).lineLimit(2...6) }
            }
            .navigationTitle("Training abschließen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Weiter trainieren") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        hideKeyboard()
                        let exact = Int(live.watch.elapsed())
                        let seconds = minutes == rounded(exact) ? exact : minutes * 60
                        let records = model.finish(duration: seconds, distance: distance, heartRate: heartRate, notes: notes)
                        saved(records)
                    }
                    .disabled(!live.workout.isCardio && live.doneSets == 0)
                }
                KeyboardDone()
            }
        }
        .onAppear {
            minutes = rounded(Int(live.watch.elapsed()))
            distance = (live.plannedDistance() * 100).rounded() / 100
        }
    }

    private func rounded(_ seconds: Int) -> Int { max(1, Int((Double(seconds) / 60).rounded())) }
}

struct DoneView: View {
    @Environment(AppModel.self) private var model
    let records: [NewRecord]
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.seal.fill").font(.system(size: 72)).foregroundStyle(.green)
            Text("Training gespeichert").font(.title.bold())
            ForEach(records, id: \.self) { r in
                Label("\(model.exercise(r.exerciseId).name): \(r.metric.title) \(metricText(r.metric, r.value, model))", systemImage: "trophy.fill").foregroundStyle(.orange)
            }
            Spacer()
            Button("Fertig") { model.showLive = false }.buttonStyle(BigButton())
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

@MainActor func metricText(_ m: Metric, _ v: Double, _ model: AppModel) -> String {
    switch m {
    case .oneRm, .weight: model.weight(v)
    case .volume: model.weight(v, 0)
    case .reps: number(v, 0)
    case .duration: clock(v)
    }
}
