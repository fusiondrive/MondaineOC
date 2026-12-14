import AppIntents
import SwiftUI
import WidgetKit

struct CityEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "城市 / 时区"
    static var defaultQuery = CityQuery()
    var id: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(ClockCity.find(id).name)", subtitle: "\(id == "local" ? "跟随设备" : id)")
    }
    static let local = CityEntity(id: "local")
    var city: ClockCity { ClockCity.find(id == "local" ? "" : id) }
}

struct CityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [CityEntity] {
        identifiers.compactMap { id in
            guard id == "local" || TimeZone(identifier: id) != nil else { return nil }
            return CityEntity(id: id)
        }
    }
    func suggestedEntities() async throws -> [CityEntity] {
        ["local", "Europe/Zurich", "America/New_York", "Asia/Shanghai", "Asia/Tokyo", "Europe/London"].map { CityEntity(id: $0) }
    }
    func entities(matching string: String) async throws -> [CityEntity] {
        ClockCity.all.filter { $0.name.localizedCaseInsensitiveContains(string) || $0.id.localizedCaseInsensitiveContains(string) }
            .map { CityEntity(id: $0.id.isEmpty ? "local" : $0.id) }
    }
    func defaultResult() async -> CityEntity? { .local }
}

enum DialAppearance: String, AppEnum {
    case system, light, dark
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "表盘外观"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .system: "跟随系统", .light: "日间", .dark: "夜间"
    ]
    var colorScheme: ColorScheme? {
        switch self { case .system: return nil; case .light: return .light; case .dark: return .dark }
    }
}

struct ClockConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Mondaine 时钟"
    static var description = IntentDescription("选择城市与表盘外观。每个小组件可单独配置。")
    @Parameter(title: "城市 / 时区") var city: CityEntity?
    @Parameter(title: "表盘外观", default: .system) var appearance: DialAppearance
}
