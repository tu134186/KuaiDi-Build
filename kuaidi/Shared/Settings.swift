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
            "kd_haptic": true,
            "kd_code": true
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

    /// 验证码识别通知（一键复制）
    static var code: Bool {
        get { d.object(forKey: "kd_code") == nil ? true : d.bool(forKey: "kd_code") }
        set { d.set(newValue, forKey: "kd_code") }
    }

    /// 验证码去重：只记最近一条的哈希+时间，不存历史全文。
    /// 返回 true 表示是新验证码、应该发通知。
    static func claimVerificationCode(_ code: String, at date: Date) -> Bool {
        guard codeEnabled else { return false }
        let hash = code.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
        let key = "\(hash)-\(Int(date.timeIntervalSince1970 / 60))"
        if d.string(forKey: "kd_last_code_key") == key { return false }
        d.set(key, forKey: "kd_last_code_key")
        d.set(code, forKey: "kd_last_code")          // 只保留最近一条
        d.set(date.timeIntervalSince1970, forKey: "kd_last_code_at")
        return true
    }

    static var codeEnabled: Bool { code }

    /// 震动反馈
    static var haptic: Bool {
        get { d.bool(forKey: "kd_haptic") }
        set { d.set(newValue, forKey: "kd_haptic") }
    }
}
