import SwiftUI
import UIKit
import UserNotifications

// MARK: - 点通知直达

enum DeepLink {
    static var pendingID: String?
    static var pendingAction: String?
}
extension Notification.Name {
    static let kdOpenPackage = Notification.Name("kdOpenPackage")
    static let kdQuickAction = Notification.Name("kdQuickAction")
}

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        KDSettings.register()
        UITableView.appearance().backgroundColor = .clear
        UICollectionView.appearance().backgroundColor = .clear

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        Notifier.registerCategory()

        LiveActivityController.shared.restore()
        // 只清重复的实时活动，保留正在显示的那个（不要一打开 App 岛就没了）
        LiveActivityController.shared.dedupe()

        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            DeepLink.pendingAction = item.type
        }

        let win = UIWindow(frame: UIScreen.main.bounds)
        win.rootViewController = UIHostingController(rootView: ContentView())
        win.makeKeyAndVisible()
        window = win
        return true
    }

    // 点通知 / 点「查看取件码」→ 直接打开那件
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                               didReceive response: UNNotificationResponse,
                               withCompletionHandler completionHandler: @escaping () -> Void) {
        if let code = response.notification.request.content.userInfo["code"] as? String {
            UIPasteboard.general.string = code
        }
        if let pid = response.notification.request.content.userInfo["pid"] as? String {
            DeepLink.pendingID = pid
            NotificationCenter.default.post(name: .kdOpenPackage, object: pid)
        }
        completionHandler()
    }

    // 主屏长按图标 → 快捷操作
    func application(_ application: UIApplication,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        DeepLink.pendingAction = shortcutItem.type
        NotificationCenter.default.post(name: .kdQuickAction, object: shortcutItem.type)
        completionHandler(true)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                               willPresent notification: UNNotification,
                               withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

// MARK: - 撤销条状态

struct UndoState: Identifiable {
    let id = UUID()
    let text: String
    let undo: () -> Void

    init(text: String, undo: @escaping () -> Void) {
        self.text = text
        self.undo = undo
    }
}

// MARK: - 主界面

struct ContentView: View {
    @ObservedObject private var store = Store.shared
    @Environment(\.scenePhase) private var phase

    @State private var status = ""
    @State private var refreshing = false
    @State private var selected: Package?
    @State private var showAdd = false
    @State private var showDiag = false
    @State private var showStats = false
    @State private var showSettings = false
    @State private var showShare = false
    @State private var showReport = false

    @State private var query = ""
    @State private var staleOnly = false
    @State private var siteFilter: String?
    @State private var gridMode = false
    @State private var expanded: Set<String> = []
    @State private var undoState: UndoState?

    var body: some View {
        NavigationView {
            ZStack(alignment: .bottom) {
                KD.bg.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        navHeader
                        summary
                        if needSearch { searchBar }
                        chips
                        if showGridHint { gridHint }
                        content
                        footerLinks
                    }
                    .padding(.bottom, 26)
                }

                if let s = undoState { undoBar(s) }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
        .sheet(item: $selected) { PackageDetailView(package: $0) }
        .sheet(isPresented: $showAdd) { AddView() }
        .sheet(isPresented: $showDiag) { DiagnosticsView() }
        .sheet(isPresented: $showStats) { StatsView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showShare) { ShareListView() }
        .sheet(isPresented: $showReport) { ReportView() }
        .task { await refresh() }
        .onAppear { KDSettings.register(); openPending() }
        .onReceive(NotificationCenter.default.publisher(for: .kdOpenPackage)) { _ in openPending() }
        .onReceive(NotificationCenter.default.publisher(for: .kdQuickAction)) { n in
            if let type = n.object as? String { runQuick(type) }
        }
        .onChange(of: phase) { p in
            if p == .active { Task { await refresh() } }
        }
    }

    // MARK: 顶部

    private var navHeader: some View {
        HStack(alignment: .bottom) {
            Text("待取")
                .font(.system(size: 32, weight: .heavy))
                .foregroundColor(KD.text)
            Spacer()
            HStack(spacing: 8) {
                navButton(gridMode ? "list.bullet" : "square.grid.2x2") {
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.18)) { gridMode.toggle() }
                }
                navButton("arrow.clockwise") {
                    Task { await refresh() }
                }
                Menu {
                    Button { showAdd = true } label: { Label("手动添加", systemImage: "plus") }
                    Button { copyAll() } label: { Label("复制全部取件码", systemImage: "doc.on.doc") }
                    Button { showShare = true } label: { Label("代取清单", systemImage: "square.and.arrow.up") }
                    Button { showReport = true } label: { Label("取件报告", systemImage: "chart.bar.doc.horizontal") }
                    Button { showStats = true } label: { Label("统计", systemImage: "chart.bar") }
                    Button { showSettings = true } label: { Label("设置", systemImage: "gearshape") }
                    Button { showDiag = true } label: { Label("诊断 / 原始短信", systemImage: "stethoscope") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(KD.sub)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(KD.card))
                        .shadow(color: .black.opacity(0.05), radius: 4, y: 1)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func navButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(KD.sub)
                .frame(width: 34, height: 34)
                .background(Circle().fill(KD.card))
                .shadow(color: .black.opacity(0.05), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
    }

    // MARK: 汇总

    private var avgStay: String {
        let a = store.active
        guard !a.isEmpty else { return "—" }
        let h = a.reduce(0.0) { $0 + Date().timeIntervalSince($1.arrivedAt) / 3600 } / Double(a.count)
        return h < 1 ? "\(Int(h * 60))分" : String(format: "%.1fh", h)
    }

    private var doneToday: Int {
        let cal = Calendar.current
        return store.items.filter {
            $0.done && !$0.ignored && ($0.doneAt.map { cal.isDateInToday($0) } ?? false)
        }.count
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(store.active.count)")
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                Text("件待取")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                if staleCount > 0 {
                    Text("\(staleCount) 件滞留")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(Color.orange.opacity(0.9)))
                }
            }
            Rectangle().fill(Color.white.opacity(0.25)).frame(height: 1).padding(.vertical, 12)
            HStack(spacing: 0) {
                stat("驿站", "\(siteCount)")
                stat("平均停留", avgStay)
                stat("今日已取", "\(doneToday)")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.04, green: 0.42, blue: 0.95),
                             Color(red: 0.35, green: 0.25, blue: 0.90)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .shadow(color: Color.blue.opacity(0.25), radius: 10, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func stat(_ k: String, _ v: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.system(size: 17, weight: .bold)).foregroundColor(.white)
            Text(k).font(.system(size: 10)).foregroundColor(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 搜索 / 筛选

    private var needSearch: Bool { store.active.count > 5 || !query.isEmpty }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(KD.sub)
            TextField("搜索取件码 / 驿站 / 快递", text: $query)
                .font(.system(size: 13.5))
                .foregroundColor(KD.text)
                .disableAutocorrection(true)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(KD.dim)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KD.card))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var siteCount: Int { Set(store.active.map { $0.site }).count }

    private var staleCount: Int { store.active.filter { $0.isStale }.count }

    private var sitesByCount: [SiteCount] {
        var m: [String: Int] = [:]
        for p in store.active { m[p.site, default: 0] += 1 }
        return m.map { SiteCount(site: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.site < $1.site : $0.count > $1.count }
    }

    private var siteChips: [SiteCount] { Array(sitesByCount.prefix(4)) }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(text: "全部 \(store.active.count)", on: !staleOnly && siteFilter == nil) {
                    staleOnly = false; siteFilter = nil
                }
                if staleCount > 0 {
                    FilterChip(text: "滞留 \(staleCount)", on: staleOnly) {
                        staleOnly = true; siteFilter = nil
                    }
                }
                ForEach(Array(siteChips.enumerated()), id: \.element.id) { _, sc in
                    FilterChip(text: "\(shortSite(sc.site)) \(sc.count)", on: siteFilter == sc.site) {
                        siteFilter = (siteFilter == sc.site) ? nil : sc.site
                        staleOnly = false
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 12)
    }

    private func chip(_ text: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            withAnimation(.easeInOut(duration: 0.15)) { action() }
        } label: {
            Text(text)
                .font(.system(size: 12, weight: on ? .semibold : .regular))
                .foregroundColor(on ? .white : KD.chipTxt)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(
                    Capsule().fill(on ? KD.accent : KD.card)
                )
                .shadow(color: .black.opacity(on ? 0.12 : 0.04), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func shortSite(_ s: String) -> String {
        for key in ["菜鸟", "丰巢", "京东", "顺丰", "中通", "圆通", "韵达", "申通", "邮政", "极兔"] {
            if s.contains(key) { return key }
        }
        return s.count > 5 ? String(s.prefix(5)) : s
    }

    private var showGridHint: Bool { !gridMode && filtered.count > 12 }

    private var gridHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "lightbulb")
                .font(.system(size: 12))
                .foregroundColor(KD.accent)
            Text("件数多，可以切到「码墙」一眼看全")
                .font(.system(size: 11.5))
                .foregroundColor(KD.sub)
            Spacer()
            Button("切换") {
                Haptic.tap()
                withAnimation { gridMode = true }
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(KD.accent)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12).fill(KD.accent.opacity(0.08)))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: 内容

    private var filtered: [Package] {
        var list = store.active
        if staleOnly { list = list.filter { $0.isStale } }
        if let s = siteFilter { list = list.filter { $0.site == s } }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.code.localizedCaseInsensitiveContains(q) ||
                $0.site.localizedCaseInsensitiveContains(q) ||
                $0.carrier.localizedCaseInsensitiveContains(q)
            }
        }
        return list
    }

    private var groups: [SiteGroup] {
        var order: [String] = []
        var map: [String: [Package]] = [:]
        for p in filtered {
            if map[p.site] == nil { order.append(p.site) }
            map[p.site, default: []].append(p)
        }
        return order.map { SiteGroup(site: $0, items: map[$0]!.sorted { $0.arrivedAt > $1.arrivedAt }) }
    }

    @ViewBuilder private var content: some View {
        if filtered.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: store.active.isEmpty ? "shippingbox" : "magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundColor(KD.dim)
                Text(store.active.isEmpty ? "全部取完了" : "没有匹配的快递")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(KD.text)
                Text(store.active.isEmpty ? "收到取件短信会自动出现在这里" : "换个关键词或筛选试试")
                    .font(.system(size: 12))
                    .foregroundColor(KD.sub)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else if gridMode {
            gridContent
        } else {
            listContent
        }
    }

    private var listContent: some View {
        VStack(spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { _, g in
                SiteSectionView(
                    group: g,
                    isOpen: expanded.contains(g.site),
                    onToggle: {
                        if expanded.contains(g.site) { expanded.remove(g.site) }
                        else { expanded.insert(g.site) }
                    },
                    onTap: { p in selected = p },
                    onDone: { p in
                        withAnimation { store.markDone(p) }
                        showUndo("已标记已取 \(p.code)") { store.restore(p) }
                    },
                    onIgnore: { p in
                        withAnimation { store.ignore(p) }
                        showUndo("已忽略 \(p.code)") { store.restore(p) }
                    },
                    onDelete: { p in
                        withAnimation { store.delete(p) }
                        status = "已删除 \(p.code)"
                    })
            }
        }
    }

    private var gridContent: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(filtered.enumerated()), id: \.element.id) { _, p in
                GridCell(p: p, shortName: shortSite(p.site)) {
                    Haptic.tap()
                    selected = p
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func rowButton(_ p: Package) -> some View {
        Button {
            Haptic.tap()
            selected = p
        } label: {
            PackageRow(p: p)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(KD.card))
                .shadow(color: .black.opacity(0.04), radius: 5, y: 1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                withAnimation { store.ignore(p) }
                showUndo("已忽略 \(p.code)") { store.restore(p) }
            } label: { Label("忽略", systemImage: "xmark.bin") }

            Button {
                withAnimation { store.markDone(p) }
                showUndo("已标记已取 \(p.code)") { store.restore(p) }
            } label: { Label("已取", systemImage: "checkmark.circle") }
            .tint(.green)
        }
    }

    // MARK: 底部

    private var footerLinks: some View {
        HStack(spacing: 9) {
            NavigationLink(destination: PickedView()) {
                footBtn("checkmark.circle", "已取 \(store.picked.count)")
            }
            .buttonStyle(.plain)
            NavigationLink(destination: IgnoredView()) {
                footBtn("xmark.bin", "已忽略 \(store.ignored.count)")
            }
            .buttonStyle(.plain)
            Button { showShare = true } label: {
                footBtn("square.and.arrow.up", "代取清单")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func footBtn(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11))
            Text(text).font(.system(size: 11.5))
        }
        .foregroundColor(KD.chipTxt)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 13).fill(KD.card))
        .shadow(color: .black.opacity(0.04), radius: 4, y: 1)
    }

    private func undoBar(_ s: UndoState) -> some View {
        HStack(spacing: 12) {
            Text(s.text)
                .font(.system(size: 12.5))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button {
                withAnimation { s.undo() }
                withAnimation { undoState = nil }
            } label: {
                Text("撤销")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(Color(red: 0.4, green: 0.72, blue: 1.0))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(Capsule().fill(Color.black.opacity(0.86)))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func showUndo(_ text: String, _ undo: @escaping () -> Void) {
        let s = UndoState(text: text, undo: undo)
        withAnimation { undoState = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if undoState?.id == s.id { withAnimation { undoState = nil } }
        }
    }

    // MARK: 动作

    private func runQuick(_ type: String) {
        DeepLink.pendingAction = nil
        switch type {
        case "kd.copy":
            copyAll()
        case "kd.speak":
            let a = store.active
            if a.isEmpty {
                Speaker.shared.speak("现在没有待取的快递")
            } else {
                var text = "还有 \(a.count) 件快递没取"
                if let f = a.first { text += "，最近的是 \(f.site)，取件码 \(f.code)" }
                Speaker.shared.speak(text)
            }
        case "kd.sync":
            Task { await refresh() }
        default:
            break
        }
    }

    private func openPending() {
        if let act = DeepLink.pendingAction, !act.isEmpty { runQuick(act) }
        guard let id = DeepLink.pendingID else { return }
        DeepLink.pendingID = nil
        if let p = store.items.first(where: { $0.id == id }) { selected = p }
    }

    private func copyAll() {
        let codes = store.active.map { $0.code }.joined(separator: "\n")
        guard !codes.isEmpty else { return }
        UIPasteboard.general.string = codes
        Haptic.success()
        status = "已复制 \(store.active.count) 个取件码"
    }

    func refresh() async {
        await MainActor.run { refreshing = true }
        let res = await Task.detached(priority: .userInitiated) { () -> SMSReadResult in
            SMSReader.read(days: 30)
        }.value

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
        let beforeIDs = Set(store.items.map { $0.id })
        let added = store.merge(parsed)
        store.prune()

        // 新件：通知 + 语音播报（只播 15 分钟内真正新到的，最多 2 条）
        let now = Date()
        var spoke = 0
        for p in store.items where !beforeIDs.contains(p.id) && !p.done && !p.ignored {
            if now.timeIntervalSince(p.arrivedAt) < 900 {
                Notifier.newPackage(p)
                if spoke < 2 {
                    Speaker.shared.announce(code: p.code, site: p.site)
                    spoke += 1
                }
            }
        }
        for (p, stage) in store.runReminders() where p.ageHours < 168 {
            Notifier.reminder(p, stage: stage)
        }

        // 验证码：15 分钟内最新一条，去重后通知（守护进程可能已发过）
        if KDSettings.code {
            for m in res.messages where now.timeIntervalSince(m.date) < 900 {
                if let code = Parser.verificationCode(m.text, sender: m.sender) {
                    if KDSettings.claimVerificationCode(code, at: m.date) {
                        Notifier.verificationCode(code)
                    }
                    break
                }
            }
        }

        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        let msg: String
        if let e = res.error {
            msg = e
        } else {
            msg = "\(df.string(from: Date())) · 短信 \(res.messages.count) 条 · 新增 \(added.added) 件"
        }
        await MainActor.run {
            status = msg
            refreshing = false
        }
    }
}
