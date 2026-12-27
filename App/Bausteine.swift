import SwiftUI

struct Card<Content: View>: View {
    var title = ""
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty { Text(title).font(.headline) }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Chip: View {
    let text: String
    var strong = false
    var body: some View {
        Text(text).font(.caption.weight(.medium))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(strong ? Color.accentColor : Color.secondary)
            .background(strong ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill), in: Capsule())
    }
}

/// Zahlenfeld. Beim Antippen ist es leer und zeigt den alten Wert blass, so tippt man direkt den neuen.
struct NumberField: View {
    @Binding var value: Double
    var digits = 2
    var width: CGFloat = 72
    var label = ""
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(number(value, digits), text: $text)
            .keyboardType(digits == 0 ? .numberPad : .decimalPad)
            .multilineTextAlignment(.center)
            .font(.body.monospacedDigit())
            .focused($focused)
            .frame(width: width, height: 40)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityLabel(label)
            .onAppear { text = number(value, digits) }
            .onChange(of: focused) { _, now in text = now ? "" : number(value, digits) }
            .onChange(of: text) { _, new in
                if focused, let v = parseNumber(new) { value = v }
            }
            .onChange(of: value) { _, new in
                if !focused { text = number(new, digits) }
            }
    }
}

/// Zahlenfeld für ganze Zahlen mit Grenzen.
struct IntField: View {
    @Binding var value: Int
    var range = 0...999
    var width: CGFloat = 64
    var label = ""
    var body: some View {
        NumberField(value: Binding(get: { Double(value) }, set: { value = clamp(Int(min($0, 100_000)), range.lowerBound, range.upperBound) }), digits: 0, width: width, label: label)
    }
}

/// Gewicht in der gewählten Einheit, gespeichert in kg.
struct WeightField: View {
    @Binding var kg: Double
    var unit: String
    var width: CGFloat = 78
    var body: some View {
        NumberField(value: Binding(get: { fromKg(kg, unit) }, set: { kg = clamp(toKg($0, unit), 0, 2000) }), digits: 2, width: width, label: "Gewicht in \(unit)")
    }
}

/// Auswahl aus einem Katalog.
struct KatalogPicker: View {
    let title: String
    let list: Liste
    @Binding var selection: String
    var all: String?
    var body: some View {
        Picker(title, selection: $selection) {
            if let all { Text(all).tag("") }
            ForEach(list.keys, id: \.self) { Text(list[$0] ?? $0).tag($0) }
        }
    }
}

/// Zeit mit Minuten und Sekunden zum Drehen.
struct TimePicker: View {
    let title: String
    @Binding var seconds: Int
    var maxMinutes = 180
    var empty = "aus"
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            HStack(spacing: 0) {
                wheel("min", 0...maxMinutes, Binding(get: { min(maxMinutes, seconds / 60) }, set: { seconds = $0 * 60 + seconds % 60 }))
                wheel("s", 0...59, Binding(get: { seconds % 60 }, set: { seconds = seconds / 60 * 60 + $0 }))
            }
            .frame(height: 130)
        } label: {
            LabeledContent(title, value: seconds > 0 ? clock(seconds) : empty)
        }
    }

    private func wheel(_ unit: String, _ range: ClosedRange<Int>, _ value: Binding<Int>) -> some View {
        Picker(unit, selection: value) {
            ForEach(Array(range), id: \.self) { Text("\($0) \(unit)").tag($0) }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

struct RingView: View {
    var share: Double
    var color = Color.accentColor
    var width: CGFloat = 12
    var body: some View {
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: width)
            Circle().trim(from: 0, to: clamp(share, 0, 1)).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
    }
}

struct BigButton: ButtonStyle {
    var color = Color.accentColor
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(color.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct KeyboardDone: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Fertig") { hideKeyboard() }
        }
    }
}

func segmentColor(_ kind: SegmentKind) -> Color {
    switch kind {
    case .warmup: .yellow
    case .steady: .blue
    case .work: .accentColor
    case .rest: .green
    case .cooldown: .teal
    }
}
