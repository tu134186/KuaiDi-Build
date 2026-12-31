import Foundation
import UserNotifications
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

// 守护进程：launchd WatchPaths 监听 sms.db-wal/sms.db 变化触发 + 每 300 秒兜底。
// 短信库签名有变化时才扫描；「滞留提醒」每轮都检查，保证 App 关着也能提醒。

let force = CommandLine.arguments.contains("--force")
let logPath = SharedStore.dirPath + "/daemon.log"
let statPath = SharedStore.dirPath + "/.laststat"

func log(_ s: String) {
    let df = DateFormatter()
    df.dateFormat = "MM-dd HH:mm:ss"
    let line = df.string(from: Date()) + " " + s + "\n"
    let fm = FileManager.default
    let data = line.data(using: .utf8)!

    if !fm.fileExists(atPath: logPath) {
        fm.createFile(atPath: logPath, contents: data,
                      attributes: [.posixPermissions: 0o600])
    } else {
        if let attrs = try? fm.attributesOfItem(atPath: logPath),
           let size = attrs[.size] as? NSNumber, size.intValue > 200_000 {
            try? "".write(toFile: logPath, atomically: true, encoding: .utf8)
        }
        if let h = FileHandle(forWritingAtPath: logPath) {
            h.seekToEndOfFile()
            h.write(data)
            h.closeFile()
        }
    }
    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: logPath)
}

func signature() -> String {
    let fm = FileManager.default
    var parts: [String] = []
    for p in [SMSReader.sourcePath, SMSReader.sourcePath + "-wal"] {
        if let a = try? fm.attributesOfItem(atPath: p) {
            let size = (a[.size] as? NSNumber)?.int64Value ?? 0
            let date = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            parts.append("\(p):\(size):\(Int(date))")
        }
    }
    return parts.joined(separator: "|")
}

let hasBundle = Bundle.main.bundleIdentifier != nil
let center = UNUserNotificationCenter.current()

func pendingCount(_ items: [Package]) -> Int {
    items.filter { !$0.done && !$0.ignored }.count
}

func notify(id: String, title: String, body: String, timeSensitive: Bool,
            pid: String? = nil, badge: Int? = nil, code: String? = nil) {
    guard hasBundle else { return }
    let c = UNMutableNotificationContent()
    c.title = title
    c.body = body
    c.sound = .default
    if let badge = badge { c.badge = NSNumber(value: badge) }
    if #available(iOS 15.0, *), timeSensitive { c.interruptionLevel = .timeSensitive }
    if let pid = pid {
        c.categoryIdentifier = "KD_PACKAGE"
        c.userInfo = ["pid": pid]
    }
    if let code = code {
        c.categoryIdentifier = "KD_CODE"
        c.userInfo = ["code": code]
    }
    let req = UNNotificationRequest(identifier: id, content: c, trigger: nil)
    center.add(req) { err in
        if let err = err { log("[notify] 失败 \(err.localizedDescription)") }
    }
}

/// 注册通知分类（与 App 内 Notifier 完全一致，避免互相覆盖）
func registerCategories() {
    guard hasBundle else { return }
    let open = UNNotificationAction(identifier: "KD_OPEN", title: "查看取件码",
                                    options: [.foreground])
    let cat = UNNotificationCategory(identifier: "KD_PACKAGE", actions: [open],
                                     intentIdentifiers: [], options: [])
    let copy = UNNotificationAction(identifier: "KD_COPY", title: "复制验证码",
                                    options: [.foreground])
    let codeCat = UNNotificationCategory(identifier: "KD_CODE", actions: [copy],
                                         intentIdentifiers: [], options: [])
    center.setNotificationCategories([cat, codeCat])
}

/// 后台更新角标（iOS 16+ setBadgeCount；旧系统靠通知 badge 字段）
func updateBadge(_ items: [Package]) {
    guard hasBundle else { return }
    let n = pendingCount(items)
    if #available(iOS 16.0, *) {
        center.setBadgeCount(n) { _ in }
    }
}

/// 后台更新已有的灵动岛活动（守护进程不能新开活动，只能更新 App 已挂载的）
func updateLive(_ items: [Package]) {
    #if canImport(ActivityKit)
    guard #available(iOS 16.1, *), KDSettings.live else { return }
    let active = items.filter { !$0.done && !$0.ignored }
        .sorted { $0.arrivedAt > $1.arrivedAt }
    guard !active.isEmpty else { return }
    let state = KDLiveAttributes.ContentState(
        count: active.count,
        stale: active.filter { $0.isStale }.count,
        code: active.first?.code ?? "",
        site: active.first?.site ?? "",
        arrivedAt: active.first?.arrivedAt ?? Date())
    for a in Activity<KDLiveAttributes>.activities {
        if #available(iOS 16.2, *) {
            Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            Task { await a.update(using: state) }
        }
    }
    #endif
}

registerCategories()

// 1. 判断短信库是否变化
let sig = signature()
var changed = force
if !force, let prev = try? String(contentsOfFile: statPath, encoding: .utf8) {
    changed = (prev != sig)
}

/// 读主列表 + 归档，并让归档状态覆盖旧状态
func loadItems() -> [Package] {
    var list = SharedStore.read()
    var resolved = SharedStore.readResolved()
    if pruneResolved(&resolved) > 0 { SharedStore.writeResolved(resolved) }
    if applyResolved(&list, resolved) > 0 { SharedStore.write(list) }
    return list
}

var items = loadItems()

// 2. 有变化才扫描短信
if changed {
    log("[scan] 开始 force=\(force)")
    let res = SMSReader.read(days: 30)
    if let e = res.error {
        log("[error] \(e)")
    } else {
        var parsed: [Package] = []
        var seen = Set<String>()
        for m in res.messages {
            guard let p = Parser.parse(m.text, sender: m.sender) else { continue }
            let pkg = Package(code: p.code, carrier: p.carrier, site: p.site,
                              arrivedAt: m.date, raw: p.text)
            guard !seen.contains(pkg.id) else { continue }
            seen.insert(pkg.id)
            parsed.append(pkg)
        }
        var resolved = SharedStore.readResolved()
        if pruneResolved(&resolved) > 0 { SharedStore.writeResolved(resolved) }
        let r = mergePackages(into: &items, from: parsed, resolved: resolved)
        applyResolved(&items, resolved)
        SharedStore.write(items)
        try? sig.write(toFile: statPath, atomically: true, encoding: .utf8)

        if r.added > 0 || r.updated > 0 {
            log("[scan] 短信 \(res.messages.count) 条 → 新增 \(r.added)，更新 \(r.updated)，在库 \(items.count)")
        }

        if hasBundle {
            WidgetCenter.shared.reloadAllTimelines()
        }
        updateBadge(items)
        updateLive(items)

        // 验证码：只看 15 分钟内最新一条，去重后通知（可一键复制）
        if KDSettings.code {
            let nowV = Date()
            for m in res.messages where nowV.timeIntervalSince(m.date) < 900 {
                if let code = Parser.verificationCode(m.text, sender: m.sender) {
                    if KDSettings.claimVerificationCode(code, at: m.date) {
                        notify(id: "code-" + code, title: "验证码 " + code,
                               body: "点「复制验证码」一键复制",
                               timeSensitive: true, code: code)
                        log("[code] 验证码通知")
                    }
                    break
                }
            }
        }

        // 新到件的通知：只推 15 分钟内新到的，避免首次导入刷屏
        let now = Date()
        var pushed = 0
        for p in r.newOnes where now.timeIntervalSince(p.arrivedAt) < 900 && pushed < 3 {
            notify(id: "new-" + p.id, title: "新快递 " + p.code,
                   body: "\(p.carrier) · \(p.site)", timeSensitive: true,
                   pid: p.id, badge: pendingCount(items))
            pushed += 1
        }
        if pushed > 0 { log("[notify] 新件 \(pushed) 条") }
    }
}

// 3. 滞留递进提醒：每轮都检查（24/36/48/72 小时，每档只响一次）
if !changed {
    items = loadItems()
}
let due = collectDueReminders(&items)
if !due.isEmpty {
    SharedStore.write(items)
    var n = 0
    for (p, stage) in due where p.ageHours < 168 {
        notify(id: "rem-\(stage)-" + p.id, title: reminderTitle(p),
               body: reminderBody(p, stage), timeSensitive: stage >= 48,
               pid: p.id, badge: pendingCount(items))
        n += 1
    }
    log("[remind] 滞留提醒 \(n) 条（最老 \(Int(items.filter { !$0.done && !$0.ignored }.map { $0.ageHours }.max() ?? 0)) 小时）")
}

// 等异步通知 / 灵动岛更新发出再退出
if changed || !due.isEmpty { Thread.sleep(forTimeInterval: 0.6) }
exit(0)
