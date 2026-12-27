import SwiftUI
import WidgetKit

@main
struct MondaineApp: App {
    var body: some Scene { WindowGroup { ClockHome() } }
}

struct ClockHome: View {
    @AppStorage("previewCity") private var cityID = ""
    @State private var search = ""
    @State private var choosingCity = false
    private var city: ClockCity { .find(cityID) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 16) {
                            AnalogClock(date: context.date, timeZone: city.timeZone, showsSeconds: true)
                                .frame(maxWidth: 420)
                            Text(context.date, format: Date.FormatStyle(timeZone: city.timeZone).hour().minute().second())
                                .font(.title.monospacedDigit())
                        }
                    }
                    Button { choosingCity = true } label: {
                        Label(city.name, systemImage: "globe").frame(minHeight: 44)
                    }
                    GroupBox("添加主屏幕小组件") {
                        Text("长按主屏幕空白处，选择编辑 → 添加小组件，搜索 Mondaine。长按已添加的小组件，选择编辑小组件，可独立选择城市与外观。这里的城市仅用于 App 预览。")
                            .font(.body).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text("小组件为 stop2go 走时：秒针 58.5 秒一圈，在 12 点停顿后分针跳一格。App 内预览为普通走时。")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationTitle("Mondaine")
            .onAppear { WidgetCenter.shared.reloadAllTimelines() }
            .sheet(isPresented: $choosingCity) {
                NavigationStack {
                    List(ClockCity.all.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }) { item in
                        Button { cityID = item.id; choosingCity = false } label: {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.id.isEmpty ? "跟随设备时区" : item.id).font(.caption).foregroundStyle(.secondary)
                            }.frame(minHeight: 44)
                        }
                    }
                    .searchable(text: $search).navigationTitle("选择城市 / 时区")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { choosingCity = false } } }
                }
            }
        }.tint(.red)
    }
}
