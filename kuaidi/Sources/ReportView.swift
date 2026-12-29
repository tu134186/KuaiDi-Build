import SwiftUI

// MARK: - 取件报告

struct ReportView: View {
    @ObservedObject private var store = Store.shared
    @Environment(\.presentationMode) private var pm

    // 一条「已取」记录（主列表里的 + 归档里的）
    private struct Pick {
        let code: String
        let site: String
        let carrier: String
        let arrived: Date
        let doneAt: Date
    }

    private struct BarItem: Identifiable {
        var id: String { name }
        let name: String
        let value: Int
    }

    private struct MonthItem: Identifiable {
        var id: String { label }
        let label: String
        let value: Int
    }

    // MARK: 数据

    private var picks: [Pick] {
        var out: [Pick] = []
        for p in store.items where p.done && !p.ignored {
            out.append(Pick(code: p.code, site: p.site, carrier: p.carrier,
                            arrived: p.arrivedAt, doneAt: p.doneAt ?? p.arrivedAt))
        }
        for r in store.history where r.done {
            out.append(Pick(code: r.code, site: r.site, carrier: r.carrier,
                            arrived: r.arrivedAt, doneAt: r.resolvedAt))
        }
        return out
    }

    private var total: Int { picks.count }

    private var thisMonth: Int {
        let cal = Calendar.current
        return picks.filter { cal.isDate($0.doneAt, equalTo: Date(), toGranularity: .month) }.count
    }

    private var avgHours: Double? {
        let valid = picks.filter { $0.doneAt > $0.arrived }
        guard !valid.isEmpty else { return nil }
        let sum = valid.reduce(0.0) { $0 + $1.doneAt.timeIntervalSince($1.arrived) }
        return sum / Double(valid.count) / 3600
    }

    private var longest: (code: String, hours: Double)? {
        let valid = picks.filter { $0.doneAt > $0.arrived }
        guard let m = valid.max(by: { $0.doneAt.timeIntervalSince($0.arrived) < $1.doneAt.timeIntervalSince($1.arrived) })
        else { return nil }
        return (m.code, m.doneAt.timeIntervalSince(m.arrived) / 3600)
    }

    private var topSites: [BarItem] {
        var m: [String: Int] = [:]
        for p in picks { m[p.site, default: 0] += 1 }
        return m.map { BarItem(name: $0.key, value: $0.value) }
            .sorted { $0.value > $1.value }
            .prefix(5).map { $0 }
    }

    private var topCarriers: [BarItem] {
        var m: [String: Int] = [:]
        for p in picks { m[p.carrier, default: 0] += 1 }
        return m.map { BarItem(name: $0.key, value: $0.value) }
            .sorted { $0.value > $1.value }
            .prefix(5).map { $0 }
    }

    private var months: [MonthItem] {
        let cal = Calendar.current
        var out: [MonthItem] = []
        for i in stride(from: 5, through: 0, by: -1) {
            guard let d = cal.date(byAdding: .month, value: -i, to: Date()) else { continue }
            let label = "\(cal.component(.month, from: d))月"
            let n = picks.filter { cal.isDate($0.doneAt, equalTo: d, toGranularity: .month) }.count
            out.append(MonthItem(label: label, value: n))
        }
        return out
    }

    // MARK: 视图

    var body: some View {
        NavigationView {
            ZStack {
                KD.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        hero
                        monthCard
                        if !topSites.isEmpty { siteCard }
                        if !topCarriers.isEmpty { carrierCard }
                        if total == 0 {
                            Text("还没有取件记录，取几次件之后这里会有数据。")
                                .font(.system(size: 12))
                                .foregroundColor(KD.sub)
                                .padding(.top, 10)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("取件报告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { pm.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(total)")
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundColor(KD.text)
                    .monospacedDigit()
                Text("件已取")
                    .font(.system(size: 13))
                    .foregroundColor(KD.sub)
                Spacer()
                Text("本月 \(thisMonth) 件")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(KD.accent)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(KD.accent.opacity(0.10)))
            }
            Rectangle().fill(KD.hair).frame(height: 1).padding(.vertical, 12)
            HStack(spacing: 0) {
                miniStat("平均存放", avgHours.map { String(format: "%.1f 小时", $0) } ?? "—")
                miniStat("最长滞留", longest.map { String(format: "%.1f 小时", $0.hours) } ?? "—")
                miniStat("常去驿站", topSites.first?.name ?? "—")
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(KD.card))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }

    private func miniStat(_ k: String, _ v: String) -> some View {
        VStack(spacing: 3) {
            Text(v)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(KD.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(k).font(.system(size: 10)).foregroundColor(KD.sub)
        }
        .frame(maxWidth: .infinity)
    }

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("最近 6 个月")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(KD.sub)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(months.enumerated()), id: \.element.id) { _, m in
                    VStack(spacing: 5) {
                        Text("\(m.value)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(KD.sub)
                            .monospacedDigit()
                        Capsule()
                            .fill(m.value > 0 ? KD.accent : KD.hair)
                            .frame(height: max(4, CGFloat(Double(m.value) / Double(maxCount)) * 80))
                        Text(m.label)
                            .font(.system(size: 9.5))
                            .foregroundColor(KD.sub)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 118, alignment: .bottom)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(KD.card))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }

    private var maxCount: Int {
        max(1, months.map { $0.value }.max() ?? 1)
    }

    private var siteCard: some View {
        barCard("常去的驿站", items: topSites, tint: KD.accent)
    }

    private var carrierCard: some View {
        barCard("承运商", items: topCarriers, tint: KD.good)
    }

    private func barCard(_ title: String, items: [BarItem], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(KD.sub)
            ForEach(Array(items.enumerated()), id: \.element.id) { _, it in
                HStack(spacing: 9) {
                    Text(it.name)
                        .font(.system(size: 11.5))
                        .foregroundColor(KD.text)
                        .frame(width: 106, alignment: .leading)
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(KD.hair)
                            Capsule().fill(tint.opacity(0.75))
                                .frame(width: max(6, geo.size.width * CGFloat(it.value) / CGFloat(max(1, items.first?.value ?? 1))))
                        }
                    }
                    .frame(height: 8)
                    Text("\(it.value)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(KD.sub)
                        .monospacedDigit()
                        .frame(width: 22, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(KD.card))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }
}
