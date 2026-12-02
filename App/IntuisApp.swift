import SwiftUI
import AppKit
import WidgetKit
import ServiceManagement

@main
struct IntuisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("showDesktop") private var showDesktop = true
    @AppStorage("floating") private var floating = false
    @AppStorage("locked") private var locked = true
    @AppStorage("palette") private var palette = 1
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Statistiques", id: "stats") { StatsView() }
        MenuBarExtra("Intuis", systemImage: "thermometer.medium") {
            Toggle("Afficher le panneau", isOn: $showDesktop)
            Toggle("Au-dessus des fenêtres", isOn: $floating)
            Toggle("Verrouiller la position (ancre)", isOn: $locked)
            Picker("Palette", selection: $palette) {
                ForEach(Theme.paletteNames.indices, id: \.self) { Text(Theme.paletteNames[$0]).tag($0) }
            }
            Divider()
            Button("Statistiques…") {
                AppMode.standalone(true)
                openWindow(id: "stats")
            }
            Button("Actualiser") { Task { await Actions.refresh() } }
            Button("Replacer en haut à gauche") { delegate.controller?.resetPosition() }
            Toggle("Lancer au démarrage", isOn: Binding(
                get: { SMAppService.mainApp.status == .enabled },
                set: { on in try? (on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()) }))
            Divider()
            Button("Quitter") { NSApp.terminate(nil) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: DesktopController?
    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = DesktopController()
    }
}

/// Premier clic pris en compte meme si le panneau n'est pas au premier plan.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Panneau pose sur le bureau (au niveau du fond d'ecran, visible sur tous les bureaux).
/// Contrairement a un widget macOS, il accepte le glissement et se met a jour instantanement.
final class DesktopController {
    private let panel: NSPanel
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    init() {
        UserDefaults.standard.register(defaults: ["showDesktop": true, "floating": false, "locked": true, "palette": 1])
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 344, height: 164),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = FirstMouseHostingView(rootView: DesktopRoot())
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.setContentSize(NSSize(width: 344, height: 164))
        if !panel.setFrameUsingName("IntuisDesktop") { resetPosition() }
        panel.setFrameAutosaveName("IntuisDesktop")
        apply()

        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.apply()
        }
        Task { await Actions.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            // Relecture reguliere, sauf pendant une ecriture en cours
            if Store.shared.pendingUntil < Date() { Task { await Actions.refresh() } }
        }
    }

    func apply() {
        let d = UserDefaults.standard
        panel.level = d.bool(forKey: "floating")
            ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        // Ancre : verrouille, glisser un curseur ne deplace jamais le panneau
        panel.isMovableByWindowBackground = !d.bool(forKey: "locked")
        if d.bool(forKey: "showDesktop") { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let f = screen.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x: f.minX + 40, y: f.maxY - 40))
    }
}

/// Meme vue que le widget (344x164), en direct.
struct DesktopRoot: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("palette") private var palette = 1
    @AppStorage("locked") private var locked = true
    /// Incremente a chaque ecriture du Store : redessin immediat, sans sondage 4 fois par seconde.
    @State private var version = 0

    var body: some View {
        let _ = version
        // Toutes les 30 s seulement : fait avancer l'heure (trait « maintenant » du planning, fin des mode manuels)
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            IntuisWidgetView(entry: IntuisEntry(date: ctx.date, snapshot: Store.shared.snapshot,
                                                tab: Store.shared.tab, error: Store.shared.lastError,
                                                energy: Store.shared.energy))
                .id(palette)   // redessin complet quand la palette change
                .padding(16)
                .frame(width: 344, height: 164)
                .background(WidgetBackground())
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Ink(scheme).border, lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    // Ancre : verrouille / deverrouille la position du panneau
                    Button { locked.toggle() } label: {
                        Image(systemName: locked ? "pin.fill" : "pin.slash")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Ink(scheme).text.opacity(locked ? 0.45 : 0.95))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2).padding(.trailing, 12)
                }
        }
        .onReceive(NotificationCenter.default.publisher(for: Store.didChange)) { _ in version += 1 }
    }
}
