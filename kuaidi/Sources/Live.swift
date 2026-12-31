import Foundation

#if canImport(ActivityKit)
import ActivityKit
#endif

/// 灵动岛 / 锁屏实时活动控制（不可用时静默跳过，不影响 App 其它功能）
final class LiveActivityController {
    static let shared = LiveActivityController()
    private var raw: Any?

    @available(iOS 16.1, *)
    private var act: Activity<KDLiveAttributes>? {
        get { raw as? Activity<KDLiveAttributes> }
        set { raw = newValue }
    }

    /// App 启动时接回已有的实时活动
    func restore() {
        guard #available(iOS 16.1, *) else { return }
        if let a = Activity<KDLiveAttributes>.activities.first { act = a }
    }

    /// 系统是否允许实时活动
    var systemEnabled: Bool {
        guard #available(iOS 16.1, *) else { return false }
        return ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// 当前挂了几个活动（>1 说明之前重复开了）
    var activeCount: Int {
        guard #available(iOS 16.1, *) else { return 0 }
        return Activity<KDLiveAttributes>.activities.count
    }

    var statusText: String {
        if !systemEnabled { return "系统未允许实时活动" }
        if activeCount == 0 { return "未挂载" }
        return "已挂载 \(activeCount) 个"
    }

    /// 结束所有活动（清掉历史遗留的重复岛）
    func endAll() {
        guard #available(iOS 16.1, *) else { return }
        for a in Activity<KDLiveAttributes>.activities {
            Task { await a.end(dismissalPolicy: .immediate) }
        }
        act = nil
    }

    /// 只清重复活动、保留一个（App 启动用，不要无条件全结束）
    func dedupe() {
        guard #available(iOS 16.1, *) else { return }
        let all = Activity<KDLiveAttributes>.activities
        guard let first = all.first else { return }
        act = first
        for a in all.dropFirst() {
            Task { await a.end(dismissalPolicy: .immediate) }
        }
    }

    /// 手动重新挂一次：先清空，再按当前待取状态重建
    func restart(count: Int, stale: Int, code: String, site: String, arrivedAt: Date) {
        guard #available(iOS 16.1, *) else { return }
        endAll()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            self.sync(count: count, stale: stale, code: code, site: site, arrivedAt: arrivedAt)
        }
    }

    /// 待取变化时调用
    func sync(count: Int, stale: Int, code: String, site: String, arrivedAt: Date) {
        guard #available(iOS 16.1, *) else { return }
        guard KDSettings.live, count > 0 else { end(); return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { end(); return }

        // 关键：先接管系统里已经在跑的活动，避免每次保存都新开一个 → 越开越多、被分成多个独立岛
        if act == nil { act = Activity<KDLiveAttributes>.activities.first }

        let state = KDLiveAttributes.ContentState(count: count, stale: stale,
                                                 code: code, site: site, arrivedAt: arrivedAt)
        if let a = act {
            if #available(iOS 16.2, *) {
                Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
            } else {
                Task { await a.update(using: state) }
            }
        } else {
            do {
                act = try Activity.request(attributes: KDLiveAttributes(startedAt: Date()),
                                           contentState: state, pushType: nil)
            } catch {
                // 系统关闭了实时活动 / 设备不支持：悄悄跳过
                raw = nil
            }
        }
    }

    func end() {
        guard #available(iOS 16.1, *) else { return }
        guard let a = act else { return }
        act = nil
        Task { await a.end(dismissalPolicy: .immediate) }
    }
}
