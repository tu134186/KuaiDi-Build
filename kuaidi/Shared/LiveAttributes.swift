import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// 灵动岛 / 锁屏实时活动共用的数据（App 与小组件扩展都编译这一份）
@available(iOS 16.1, *)
struct KDLiveAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var count: Int        // 待取总数
        var stale: Int        // 滞留数
        var code: String      // 最近一件取件码
        var site: String      // 驿站
        var arrivedAt: Date   // 最近一件到达时间
    }
    var startedAt: Date
}
