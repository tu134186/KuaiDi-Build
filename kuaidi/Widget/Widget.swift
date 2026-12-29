import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let items: [Package]
    var hasDataFile: Bool = true
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), items: demo) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), items: load(), hasDataFile: readable()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let e = Entry(date: Date(), items: load(), hasDataFile: readable())
        let next = Calendar.current.date(byAdding: .minute, value: 2, to: Date())
            ?? Date().addingTimeInterval(120)
        completion(Timeline(entries: [e], policy: .after(next)))
    }

    private var demo: [Package] {
        [Package(code: "6-7-9486", carrier: "菜鸟", site: "33 栋店",
                 arrivedAt: Date().addingTimeInterval(-8600)),
         Package(code: "5-2-1234", carrier: "菜鸟", site: "西乡菜鸟驿站",
                 arrivedAt: Date().addingTimeInterval(-94000))]
    }

    private func readable() -> Bool {
        SharedStore.readPaths().contains { FileManager.default.isReadableFile(atPath: $0) }
    }

    private func load() -> [Package] {
        SharedStore.read()
            .filter { !$0.done && !$0.ignored }
            .sorted { $0.arrivedAt > $1.arrivedAt }
    }
}

struct KuaiDiWidget: Widget {
    let kind = "KuaiDiWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MediumView(entry: entry)
        }
        .configurationDisplayName("待取快递")
        .description("左边总件数，右边最近的取件码")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - 中号视图

struct MediumView: View {
    @Environment(\.colorScheme) var scheme
    let entry: Entry

    private var stale: Int { entry.items.filter { $0.isStale }.count }
    private var sites: Int { Set(entry.items.map { $0.site }).count }
    private var shown: [Package] { Array(entry.items.prefix(2)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 顶部
            HStack(spacing: 6) {
                Circle().fill(Color.blue).frame(width: 6, height: 6)
                Text("待取快递")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                Spacer()
                Text(timeText)
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 14) {
                // 左：总数
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(entry.items.count)")
                            .font(.system(size: 44, weight: .heavy, design: .rounded))
                            .foregroundColor(.primary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text("件")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Text("\(sites) 个驿站")
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                    if stale > 0 {
                        HStack(spacing: 4) {
                            Circle().fill(Color.orange).frame(width: 5, height: 5)
                            Text("\(stale) 件滞留")
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .frame(width: 84, alignment: .leading)

                Rectangle()
                    .fill(Color.primary.opacity(0.07))
                    .frame(width: 1)
                    .padding(.vertical, 2)

                // 右：最近两件
                if entry.items.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.hasDataFile ? "全部取完了" : "还没同步")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                        Text(entry.hasDataFile ? "收到取件短信会自动出现" : "打开 App 刷新一次")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { idx, p in
                            row(p)
                            if idx < shown.count - 1 { hairline }
                        }
                        if entry.items.count > shown.count {
                            HStack {
                                Text("另有 \(entry.items.count - shown.count) 件")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .padding(.top, 3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground(bg)
    }

    private var bg: some View {
        LinearGradient(colors: scheme == .dark
                       ? [Color(red: 0.078, green: 0.082, blue: 0.102),
                          Color(red: 0.043, green: 0.047, blue: 0.055)]
                       : [Color.white, Color(red: 0.973, green: 0.973, blue: 0.980)],
                       startPoint: .top, endPoint: .bottom)
    }

    private func row(_ p: Package) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(p.isStale ? Color.orange : Color.blue)
                .frame(width: 3, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.code)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(p.carrier) · \(p.site)")
                    .font(.system(size: 9.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(shortStay(p.arrivedAt))
                .font(.system(size: 9))
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 5)
    }

    private var hairline: some View {
        Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
    }

    private var timeText: String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return "更新 " + df.string(from: entry.date)
    }

    private func shortStay(_ d: Date) -> String {
        let h = Date().timeIntervalSince(d) / 3600
        if h < 1 { return "\(max(1, Int(h * 60)))分" }
        if h < 24 { return String(format: "%.1fh", h) }
        return String(format: "%.0f天", h / 24)
    }
}

extension View {
    @ViewBuilder
    func widgetBackground<V: View>(_ v: V) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { v }
        } else {
            background(v)
        }
    }
}

@main
struct WidgetBundleMain: WidgetBundle {
    var body: some Widget {
        KuaiDiWidget()
        if #available(iOS 16.1, *) {
            KDLiveActivityWidget()
        }
    }
}
