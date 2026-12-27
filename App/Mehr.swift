import SwiftUI
import UniformTypeIdentifiers

struct MoreView: View {
    @Environment(AppModel.self) private var model
    @State private var share: SharedFile?
    @State private var pickFile = false

    struct SharedFile: Identifiable { let url: URL; var id: URL { url } }

    var body: some View {
        NavigationStack {
            Form {
                Section { NavigationLink { ExerciseList() } label: { Label("Übungen", systemImage: "books.vertical") } }
                settings
                Section {
                    Button { send { try model.exchangeFile() } } label: { Label("An den PC schicken", systemImage: "square.and.arrow.up") }
                    Button { pickFile = true } label: { Label("Vom PC übernehmen", systemImage: "square.and.arrow.down") }
                } header: { Text("Abgleich mit dem PC") } footer: {
                    Text("Schick dir die Datei zum Beispiel per Mail oder iCloud Drive. Am PC liest du sie im Profil mit „Vom iPhone übernehmen“ ein. Es wird nur ergänzt, nie gelöscht. Termine werden nicht abgeglichen.")
                }
                Section {
                    Button { send { try model.backupFile() } } label: { Label("Sicherung erstellen", systemImage: "externaldrive") }
                    Button { pickFile = true } label: { Label("Sicherung laden", systemImage: "arrow.counterclockwise") }
                } header: { Text("Sicherung") } footer: {
                    Text("Deine Daten liegen nur auf diesem iPhone. Löschst du die App, sind sie weg. Mach deshalb ab und zu eine Sicherung.")
                }
                Section { LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") } footer: {
                    Text("1RM, Dauer und geplante Distanzen sind Schätzwerte. Bei Schmerzen aufhören.")
                }
            }
            .navigationTitle("Mehr")
            .toolbar { KeyboardDone() }
        }
        .sheet(item: $share) { ShareSheet(url: $0.url) }
        .fileImporter(isPresented: $pickFile, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): model.openFile(url)
            case .failure(let error): model.notice = Notice(title: "Datei nicht geöffnet", text: error.localizedDescription)
            }
        }
    }

    private var settings: some View {
        Section("Einstellungen") {
            TextField("Dein Name", text: setting(\.name))
            Picker("Gewicht in", selection: setting(\.unit)) { Text("kg").tag("kg"); Text("lb").tag("lb") }
            Stepper("Wochenziel: \(model.library.settings.weeklyGoal) Trainings", value: setting(\.weeklyGoal), in: 1...7)
            Picker("Design", selection: setting(\.appearance)) { Text("Wie iPhone").tag("system"); Text("Hell").tag("light"); Text("Dunkel").tag("dark") }
            Toggle("Töne im Training", isOn: setting(\.sound))
            Toggle("Mitteilung bei Pausenende", isOn: setting(\.restNotification))
        }
    }

    private func setting<T>(_ path: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { model.library.settings[keyPath: path] }, set: { new in model.change { $0.settings[keyPath: path] = new } })
    }

    private func send(_ make: () throws -> URL) {
        do { share = SharedFile(url: try make()) } catch { model.notice = Notice(title: "Datei nicht erstellt", text: error.localizedDescription) }
    }
}
