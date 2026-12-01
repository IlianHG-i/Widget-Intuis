import SwiftUI
import WidgetKit

@main
struct IntuisApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentSize)
    }
}

/// Apercu interactif : exactement la vue du widget (344x164), mise a jour en direct.
struct ContentView: View {
    @State private var loading = false
    @AppStorage("palette") private var palette = 0

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                IntuisWidgetView(entry: IntuisEntry(date: ctx.date, snapshot: Store.shared.snapshot,
                                                    tab: Store.shared.tab, error: Store.shared.lastError))
                    .id(palette)   // force le redessin complet quand la palette change
                    .padding(16)
                    .frame(width: 344, height: 164)
                    .background(Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            Picker("Palette", selection: $palette) {
                ForEach(Theme.paletteNames.indices, id: \.self) { Text(Theme.paletteNames[$0]).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            HStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(statusText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(loading ? "…" : "Actualiser") { Task { await reload() } }.disabled(loading)
                Button("Recharger le widget") { WidgetCenter.shared.reloadAllTimelines() }
            }
            .controlSize(.small)
        }
        .padding(20)
        .preferredColorScheme(.dark)
        .task {
            // Lecture au lancement, puis toutes les 30 s (sauf pendant une ecriture en cours)
            while !Task.isCancelled {
                if Store.shared.pendingUntil < Date() { await Actions.refresh() }
                WidgetCenter.shared.reloadAllTimelines()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    private var statusText: String {
        if let e = Store.shared.lastError { return "Erreur : \(e)" }
        guard let t = Store.shared.snapshot?.fetchedAt else { return "Connexion…" }
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        return "Dernière lecture \(f.string(from: t))"
    }

    private func reload() async {
        loading = true
        await Actions.refresh()
        WidgetCenter.shared.reloadAllTimelines()
        loading = false
    }
}
