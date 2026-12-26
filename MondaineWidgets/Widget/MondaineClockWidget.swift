import SwiftUI
import WidgetKit

struct ClockEntry: TimelineEntry {
    let date: Date
    let configuration: ClockConfiguration
    /// Hands are turned by the system between entries; false for previews and the public fallback.
    var isLive = false

    static func timeline(_ configuration: ClockConfiguration) -> Timeline<ClockEntry> {
        #if os(macOS)
        if SystemClockMotion.driver(date: .now, timeZone: .current) != nil {
            // Each entry carries five minutes of motion, so entries three minutes apart can be up to two minutes late.
            // One hour keeps the archive near 3.5 MB; the system silently rejected one of about 11 MB.
            return Timeline(entries: ClockSchedule.dates(from: .now, minutes: 60, every: 3)
                .map { ClockEntry(date: $0, configuration: configuration, isLive: true) }, policy: .atEnd)
        }
        #endif
        return Timeline(entries: ClockSchedule.dates(from: .now)
            .map { ClockEntry(date: $0, configuration: configuration) }, policy: .atEnd)
    }
}

struct ClockProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, configuration: ClockConfiguration())
    }
    func snapshot(for configuration: ClockConfiguration, in context: Context) async -> ClockEntry {
        ClockEntry(date: .now, configuration: configuration)
    }
    func timeline(for configuration: ClockConfiguration, in context: Context) async -> Timeline<ClockEntry> {
        ClockEntry.timeline(configuration)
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

    private var driver: ClockHandDriver? {
        #if os(macOS)
        entry.isLive ? SystemClockMotion.driver(date: entry.date, timeZone: city.timeZone) : nil
        #else
        nil
        #endif
    }

    var body: some View {
        let driver = driver
        Group {
            if renderingMode == .fullColor {
                AnalogClock(date: entry.date, timeZone: city.timeZone, showsSeconds: driver != nil, driver: driver)
            } else {
                VectorClock(date: entry.date, timeZone: city.timeZone, showsSeconds: driver != nil, driver: driver)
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
        .description("经典铁路钟表盘。可独立选择全球时区。")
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
        completion(ClockEntry.timeline(ClockConfiguration()))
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
