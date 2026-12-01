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
        Task {
            await Actions.refresh()
            let entry = cachedEntry()
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(5 * 60))))
        }
    }

    private func cachedEntry() -> IntuisEntry {
        IntuisEntry(date: Date(), snapshot: Store.shared.snapshot, tab: Store.shared.tab,
                    error: Store.shared.lastError)
    }
}

struct IntuisWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "IntuisWidget", provider: Provider()) { entry in
            IntuisWidgetView(entry: entry)
                .containerBackground(for: .widget) { Theme.background }
        }
        .configurationDisplayName("Radiateurs Intuis")
        .description("Température par pièce, curseurs de consigne et modes du planning.")
        .supportedFamilies([.systemLarge, .systemExtraLarge])
    }
}

@main
struct IntuisWidgetBundle: WidgetBundle {
    var body: some Widget { IntuisWidget() }
}
