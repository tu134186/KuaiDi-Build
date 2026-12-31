import Foundation
import Combine
import WidgetKit
import UIKit

final class Store: ObservableObject {
    static let shared = Store()

    @Published var items: [Package] = []
    /// 已处理归档（已取 / 已忽略的永久记号），不在列表里显示
    private var resolved: [String: Resolved] = [:]
    private var lastArrival: Date?

    private init() { reload() }

    var active: [Package] {
        items.filter { !$0.done && !$0.ignored }
             .sorted { $0.arrivedAt > $1.arrivedAt }
    }

    var picked: [Package] {
        items.filter { $0.done && !$0.ignored }
             .sorted { ($0.doneAt ?? $0.arrivedAt) > ($1.doneAt ?? $1.arrivedAt) }
    }

    /// 归档历史（用于取件报告）——删掉的不算
    var history: [Resolved] { resolved.values.filter { $0.deleted != true } }

    /// 已取记录（主列表 + 归档按 id 去重，同一件只算一次）——报告与统计共用
    var pickRecords: [(id: String, code: String, site: String, carrier: String, arrived: Date, doneAt: Date)] {
        var map: [String: (id: String, code: String, site: String, carrier: String, arrived: Date, doneAt: Date)] = [:]
        for r in history where r.done {
            map[r.id] = (r.id, r.code, r.site, r.carrier, r.arrivedAt, r.resolvedAt)
        }
        for p in items where p.done && !p.ignored {   // 主列表优先（doneAt 更准）
            map[p.id] = (p.id, p.code, p.site, p.carrier, p.arrivedAt, p.doneAt ?? p.arrivedAt)
        }
        return Array(map.values)
    }

    var ignored: [Package] {
        items.filter { $0.ignored && !$0.done }
             .sorted { $0.arrivedAt > $1.arrivedAt }
    }

    /// 从共享文件重新读取（守护进程可能刚写过）
    func reload() {
        resolved = SharedStore.readResolved()
        if pruneResolved(&resolved) > 0 { SharedStore.writeResolved(resolved) }
        items = SharedStore.read()
        // 主列表里如果被别的进程写回了旧状态，按归档纠正
        if applyResolved(&items, resolved) > 0 { SharedStore.write(items) }
        lastArrival = active.first?.arrivedAt
    }

    func save() {
        SharedStore.write(items)
        SharedStore.writeResolved(resolved)

        // 灵动岛 / 锁屏实时活动跟随待取状态
        let a = active
        LiveActivityController.shared.sync(count: a.count,
                                           stale: a.filter { $0.isStale }.count,
                                           code: a.first?.code ?? "",
                                           site: a.first?.site ?? "",
                                           arrivedAt: a.first?.arrivedAt ?? Date())
        WidgetCenter.shared.reloadAllTimelines()
        let n = items.filter { !$0.done && !$0.ignored }.count
        DispatchQueue.main.async {
            UIApplication.shared.applicationIconBadgeNumber = n
        }
    }

    @discardableResult
    func merge(_ incoming: [Package]) -> (added: Int, updated: Int) {
        let r = mergePackages(into: &items, from: incoming, resolved: resolved)
        if r.added > 0 || r.updated > 0 { save() }
        return (r.added, r.updated)
    }

    /// 计算并标记本轮应提醒的滞留档位
    func runReminders() -> [(Package, Int)] {
        let due = collectDueReminders(&items)
        if !due.isEmpty { save() }
        return due
    }

    // MARK: - 状态变更（全部同步维护归档）

    private func archive(_ p: Package) {
        resolved[p.id] = Resolved(id: p.id, code: p.code, site: p.site, carrier: p.carrier,
                                  arrivedAt: p.arrivedAt, done: p.done, ignored: p.ignored,
                                  resolvedAt: Date())
    }

    func markDone(_ p: Package, _ value: Bool = true) {
        guard let idx = items.firstIndex(where: { $0.id == p.id }) else { return }
        items[idx].done = value
        items[idx].doneAt = value ? Date() : nil
        if value {
            items[idx].ignored = false
            archive(items[idx])
        } else {
            items[idx].ignored = false
            resolved.removeValue(forKey: p.id)
        }
        save()
    }

    func ignore(_ p: Package) {
        guard let idx = items.firstIndex(where: { $0.id == p.id }) else { return }
        items[idx].ignored = true
        archive(items[idx])
        save()
    }

    /// 撤销：不管是「已取」还是「已忽略」，都放回待取
    func restore(_ p: Package) {
        guard let idx = items.firstIndex(where: { $0.id == p.id }) else { return }
        items[idx].done = false
        items[idx].ignored = false
        items[idx].doneAt = nil
        resolved.removeValue(forKey: p.id)
        save()
    }

    /// 彻底删除一条（测试件 / 不想要的）：列表里移除，并留归档记号，短信重扫也不会回来
    func delete(_ p: Package) {
        resolved[p.id] = Resolved(id: p.id, code: p.code, site: p.site, carrier: p.carrier,
                                  arrivedAt: p.arrivedAt, done: true, ignored: true,
                                  resolvedAt: Date(), deleted: true)
        items.removeAll { $0.id == p.id }
        save()
    }

    func addManual(code: String, site: String, carrier: String) -> Bool {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty else { return false }
        let s = site.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Package(code: c, carrier: carrier.isEmpty ? "手动" : carrier,
                        site: s.isEmpty ? "手动添加" : s, source: "manual")
        if items.contains(where: { $0.id == p.id }) { return false }
        // 手动重新添加 = 用户想再看这件，撤掉归档
        resolved.removeValue(forKey: p.id)
        items.append(p)
        save()
        return true
    }

    /// 清理：已取 / 已忽略的件在列表里最多留 30 天，清走时写进归档，防止短信重新导入
    func prune() {
        if pruneResolved(&resolved) > 0 { SharedStore.writeResolved(resolved) }
        let now = Date()
        var keep: [Package] = []
        var changed = false
        for p in items {
            if p.done || p.ignored {
                let t = p.done ? (p.doneAt ?? p.arrivedAt) : p.arrivedAt
                if now.timeIntervalSince(t) > 30 * 86400 {
                    archive(p)
                    changed = true
                    continue
                }
            }
            keep.append(p)
        }
        if changed {
            items = keep
            save()
        }
    }
}
