import SwiftUI
import WidgetKit

@main
struct IntuisApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @State private var snap: Snapshot?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Intuis").font(.largeTitle.bold())
            if let snap {
                Text("\(snap.homeName) · extérieur \(fmt(snap.outdoorTemp))").foregroundStyle(.secondary)
                ForEach(snap.rooms) { r in
                    HStack {
                        Text(r.name)
                        Spacer()
                        Text("\(fmt(r.measured)) → \(fmt(r.setpoint))").monospacedDigit()
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
            HStack {
                Button(loading ? "Connexion…" : "Tester la connexion") { Task { await load() } }
                    .disabled(loading)
                Button("Recharger le widget") { WidgetCenter.shared.reloadAllTimelines() }
            }
            Divider()
            Text("Ajouter le widget : clic droit sur le bureau → Modifier les widgets → Intuis (grand format).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(24).frame(width: 420)
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let s = try await IntuisClient.shared.fetchSnapshot()
            Store.shared.snapshot = s
            snap = s; error = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch { self.error = error.localizedDescription }
    }
}
