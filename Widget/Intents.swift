import AppIntents
import WidgetKit

struct SelectTabIntent: AppIntent {
    static let title: LocalizedStringResource = "Changer d'onglet"
    @Parameter(title: "Onglet") var tab: String
    init() {}
    init(tab: String) { self.tab = tab }
    func perform() async throws -> some IntentResult {
        Store.shared.tab = tab
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct SetTempIntent: AppIntent {
    static let title: LocalizedStringResource = "Régler la température"
    @Parameter(title: "Pièce") var roomId: String
    @Parameter(title: "Température") var temp: Double
    init() {}
    init(roomId: String, temp: Double) { self.roomId = roomId; self.temp = temp }
    func perform() async throws -> some IntentResult {
        await Actions.setTemp(roomId: roomId, temp: temp)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct SetModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Changer de mode"
    @Parameter(title: "Mode") var mode: String
    init() {}
    init(mode: String) { self.mode = mode }
    func perform() async throws -> some IntentResult {
        await Actions.setMode(mode)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ApplyZoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Appliquer une zone"
    @Parameter(title: "Zone") var zoneId: Int
    init() {}
    init(zoneId: Int) { self.zoneId = zoneId }
    func perform() async throws -> some IntentResult {
        await Actions.applyZone(id: zoneId)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct RoomToScheduleIntent: AppIntent {
    static let title: LocalizedStringResource = "Retour au planning"
    @Parameter(title: "Pièce") var roomId: String
    init() {}
    init(roomId: String) { self.roomId = roomId }
    func perform() async throws -> some IntentResult {
        await Actions.roomToSchedule(roomId: roomId)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ToggleEveningIntent: AppIntent {
    static let title: LocalizedStringResource = "Soir : chauffer ou non"
    init() {}
    func perform() async throws -> some IntentResult {
        await Actions.toggleEvening()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualiser"
    init() {}
    func perform() async throws -> some IntentResult {
        await Actions.refresh()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ResetIntent: AppIntent {
    static let title: LocalizedStringResource = "Revenir au planning"
    init() {}
    func perform() async throws -> some IntentResult {
        await Actions.resetToPlanning()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct WeekendIntent: AppIntent {
    static let title: LocalizedStringResource = "Weekend"
    init() {}
    func perform() async throws -> some IntentResult {
        await Actions.toggleWeekend()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
