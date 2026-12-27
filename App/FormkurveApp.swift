import SwiftUI

@main
struct FormkurveApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.accentColor)
                .preferredColorScheme(model.library.settings.appearance == "dark" ? .dark : model.library.settings.appearance == "light" ? .light : nil)
                .onOpenURL { model.openFile($0) }
                .onChange(of: phase) { _, new in
                    if new != .active { model.saveNow() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView {
            TodayView().tabItem { Label("Heute", systemImage: "house") }
            WorkoutsView().tabItem { Label("Training", systemImage: "dumbbell") }
            PlannerView().tabItem { Label("Planer", systemImage: "calendar") }
            ProgressPage().tabItem { Label("Fortschritt", systemImage: "chart.line.uptrend.xyaxis") }
            MoreView().tabItem { Label("Mehr", systemImage: "ellipsis") }
        }
        .fullScreenCover(isPresented: $model.showLive) { LiveView().environment(model) }
        .noticeAlert(model, when: !model.showLive)
        .confirmationDialog("Alle Daten durch die Sicherung ersetzen?", isPresented: Binding(get: { model.pendingBackup != nil }, set: { if !$0 { model.pendingBackup = nil } }), titleVisibility: .visible) {
            Button("Ersetzen", role: .destructive) { model.restoreBackup() }
        } message: { Text("Der jetzige Stand auf dem iPhone geht dabei verloren.") }
    }
}

extension View {
    /// Meldungen erscheinen immer auf der obersten Ansicht, also entweder in der App oder im laufenden Training.
    @MainActor func noticeAlert(_ model: AppModel, when active: Bool) -> some View {
        alert(model.notice?.title ?? "", isPresented: Binding(get: { active && model.notice != nil }, set: { if !$0 && active { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice?.text ?? "")
        }
    }
}
