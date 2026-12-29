import Foundation

/// App / 守护进程 / 小组件共用的轻量设置（UserDefaults，走 App Group）
enum KDSettings {
    static let suite = "group.com.minis.kuaidi"

    static var d: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }

    static func register() {
        d.register(defaults: [
            "kd_voice": true,
            "kd_live": true,
            "kd_haptic": true
        ])
    }

    /// 新快递语音播报
    static var voice: Bool {
        get { d.bool(forKey: "kd_voice") }
        set { d.set(newValue, forKey: "kd_voice") }
    }

    /// 灵动岛 / 锁屏实时活动
    static var live: Bool {
        get { d.bool(forKey: "kd_live") }
        set { d.set(newValue, forKey: "kd_live") }
    }

    /// 震动反馈
    static var haptic: Bool {
        get { d.bool(forKey: "kd_haptic") }
        set { d.set(newValue, forKey: "kd_haptic") }
    }
}
