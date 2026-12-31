import Foundation
import UserNotifications

/// App 侧通知封装：走系统本地通知通道，横幅/声音/震动由系统通知设置决定
enum Notifier {
    /// 通知分类：点一下直达那件快递
    static let categoryID = "KD_PACKAGE"
    /// 验证码通知分类：一键复制
    static let codeCategoryID = "KD_CODE"
    static let copyActionID = "KD_COPY"

    static func registerCategory() {
        let open = UNNotificationAction(identifier: "KD_OPEN", title: "查看取件码",
                                        options: [.foreground])
        let cat = UNNotificationCategory(identifier: categoryID, actions: [open],
                                         intentIdentifiers: [], options: [])
        let copy = UNNotificationAction(identifier: copyActionID, title: "复制验证码",
                                        options: [.foreground])
        let codeCat = UNNotificationCategory(identifier: codeCategoryID, actions: [copy],
                                             intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat, codeCat])
    }

    /// 验证码通知：显示码本身，点「复制验证码」或点通知都复制
    static func verificationCode(_ code: String) {
        let c = UNMutableNotificationContent()
        c.title = "验证码 " + code
        c.body = "点「复制验证码」一键复制"
        c.sound = .default
        if #available(iOS 15.0, *) { c.interruptionLevel = .timeSensitive }
        c.categoryIdentifier = codeCategoryID
        c.userInfo = ["code": code]
        let req = UNNotificationRequest(identifier: "code-" + code, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func post(id: String, title: String, body: String,
                     timeSensitive: Bool = true, pid: String? = nil) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        if #available(iOS 15.0, *) {
            if timeSensitive { c.interruptionLevel = .timeSensitive }
        }
        if let pid = pid {
            c.categoryIdentifier = categoryID
            c.userInfo = ["pid": pid]
        }
        let req = UNNotificationRequest(identifier: id, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    static func newPackage(_ p: Package) {
        post(id: "new-" + p.id, title: "新快递 " + p.code,
             body: "\(p.carrier) · \(p.site)", pid: p.id)
    }

    static func reminder(_ p: Package, stage: Int) {
        post(id: "rem-\(stage)-" + p.id, title: reminderTitle(p),
             body: reminderBody(p, stage), timeSensitive: stage >= 48, pid: p.id)
    }
}
