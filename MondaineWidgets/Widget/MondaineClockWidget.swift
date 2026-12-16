import SwiftUI
import WidgetKit

struct ClockEntry: TimelineEntry {
    let date: Date
    let configuration: ClockConfiguration
}

struct ClockProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, configuration: ClockConfiguration())
    }
    func snapshot(for configuration: ClockConfiguration, in context: Context) async -> ClockEntry {
        ClockEntry(date: .now, configuration: configuration)
    }
    func timeline(for configuration: ClockConfiguration, in context: Context) async -> Timeline<ClockEntry> {
        let entries = ClockSchedule.dates(from: .now).map { ClockEntry(date: $0, configuration: configuration) }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct ClockWidgetView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    /// macOS desktop widgets drop to `.vibrant` whenever an app window is in front, and
    /// tinted/clear styles report `.accented`; both discard bitmap colour.
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var city: ClockCity { entry.configuration.city?.city ?? .local }
    private var scheme: ColorScheme { entry.configuration.appearance.colorScheme ?? systemScheme }
    private var isLandscape: Bool { family == .systemMedium || family == .systemExtraLarge }

    var body: some View {
        Group {
            if renderingMode == .fullColor {
                AnalogClock(date: entry.date, timeZone: city.timeZone)
            } else {
                VectorClock(date: entry.date, timeZone: city.timeZone)
            }
        }
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.colorScheme, scheme)
            .containerBackground(for: .widget) {
                Image(isLandscape ? "fs_bg_land" : "fs_bg_port")
                    .resizable().scaledToFill()
                    .environment(\.colorScheme, scheme)
            }
    }

}

extension ClockWidgetView {
    static var families: [WidgetFamily] {
        #if os(macOS)
        [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

struct MondaineClockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "MondaineWorldClock", intent: ClockConfiguration.self, provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Mondaine 时钟")
        .description("经典铁路钟表盘。可独立选择全球时区，无 stop2go 或秒针动画。")
        .contentMarginsDisabled()
        .supportedFamilies(ClockWidgetView.families)
    }
}

#Preview(as: .systemSmall) {
    MondaineClockWidget()
} timeline: {
    ClockEntry(date: .now, configuration: ClockConfiguration())
}

#Preview(as: .systemMedium) {
    MondaineClockWidget()
} timeline: {
    ClockEntry(date: .now, configuration: ClockConfiguration())
}

#Preview(as: .systemLarge) {
    MondaineClockWidget()
} timeline: {
    ClockEntry(date: .now, configuration: ClockConfiguration())
}


/// Local clock deliberately has no AppIntent dependency: it works even when the
/// simulator's Siri/VoiceShortcuts configuration service is unavailable.
struct LocalClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, configuration: ClockConfiguration())
    }
    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(ClockEntry(date: .now, configuration: ClockConfiguration()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        completion(Timeline(entries: ClockSchedule.dates(from: .now).map {
            ClockEntry(date: $0, configuration: ClockConfiguration())
        }, policy: .atEnd))
    }
}

struct LocalClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MondaineClock", provider: LocalClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Mondaine 当地时钟")
        .description("跟随设备时区与外观的经典时钟，无需配置。")
        .contentMarginsDisabled()
        .supportedFamilies(ClockWidgetView.families)
    }
}

@main
struct MondaineWidgetBundle: WidgetBundle {
    var body: some Widget {
        LocalClockWidget()
        MondaineClockWidget()
    }
}
