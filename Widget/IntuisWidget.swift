import WidgetKit
import SwiftUI

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> IntuisEntry {
        IntuisEntry(date: Date(), snapshot: .sample, tab: "now", error: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (IntuisEntry) -> Void) {
        completion(context.isPreview
            ? IntuisEntry(date: Date(), snapshot: .sample, tab: "now", error: nil)
            : cachedEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<IntuisEntry>) -> Void) {
        let pending = Store.shared.pendingUntil
        if pending > Date() {
            // Ecriture recente : on affiche l'etat local tout de suite, puis on relira le serveur juste apres.
            completion(Timeline(entries: [cachedEntry()], policy: .after(pending.addingTimeInterval(2))))
            return
        }
        Task {
            await Actions.refresh()
            completion(Timeline(entries: [cachedEntry()], policy: .after(Date().addingTimeInterval(5 * 60))))
        }
    }

    private func cachedEntry() -> IntuisEntry {
        IntuisEntry(date: Date(), snapshot: Store.shared.snapshot, tab: Store.shared.tab,
                    error: Store.shared.lastError, energy: Store.shared.energy)
    }
}

struct IntuisWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "IntuisMediumWidget", provider: Provider()) { entry in
            IntuisWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Radiateurs Intuis")
        .description("Température par pièce, curseurs de consigne et modes du planning.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct IntuisWidgetBundle: WidgetBundle {
    var body: some Widget { IntuisWidget() }
}
