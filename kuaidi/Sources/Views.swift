import SwiftUI
import UIKit

// MARK: - 列表行

struct PackageRow: View {
    let p: Package

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(p.isStale ? KD.warn : carrierColor(p.carrier))
                    .frame(width: 3, height: 38)

                VStack(alignment: .leading, spacing: 4) {
                    Text(p.code)
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundColor(KD.text)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    HStack(spacing: 6) {
                        if p.isStale {
                            Text("滞留")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2.5)
                                .background(Capsule().fill(KD.warn))
                        }
                        CarrierBadge(carrier: p.carrier)
                        Text(p.site)
                            .font(.system(size: 11))
                            .foregroundColor(KD.sub)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(kdStay(p.arrivedAt))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(p.isStale ? KD.warn : KD.sub)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(KD.dim)
            }
            StayProgress(arrivedAt: p.arrivedAt)
                .padding(.leading, 14)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - 详情

struct PackageDetailView: View {
    let package: Package
    @ObservedObject private var store = Store.shared
    @Environment(\.presentationMode) private var pm
    @State private var showPass = false
    @State private var copied = false

    private var live: Package {
        store.items.first(where: { $0.id == package.id }) ?? package
    }

    var body: some View {
        NavigationView {
            ZStack {
                KD.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        // 取件码卡
                        VStack(spacing: 8) {
                            Text(live.code)
                                .font(.system(size: 52, weight: .heavy, design: .rounded))
                                .foregroundColor(KD.text)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Text("\(live.carrier) · \(live.site)")
                                .font(.system(size: 12.5))
                                .foregroundColor(KD.sub)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                        .background(RoundedRectangle(cornerRadius: 22).fill(KD.card))
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)

                        // 信息
                        VStack(spacing: 0) {
                            infoRow("mappin.circle", "驿站", live.site)
                            hairline
                            infoRow("shippingbox", "承运商", live.carrier)
                            hairline
                            infoRow("clock", "到达", fullDate(live.arrivedAt))
                            hairline
                            infoRow("hourglass", "已停留", kdStay(live.arrivedAt))
                            hairline
                            infoRow("tag", "状态",
                                    live.done ? "已取" : (live.ignored ? "已忽略" : "待取"))
                        }
                        .background(RoundedRectangle(cornerRadius: 20).fill(KD.card))
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)

                        if !live.raw.isEmpty {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("原始短信")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(KD.sub)
                                Text(live.raw)
                                    .font(.system(size: 12))
                                    .foregroundColor(KD.sub)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 18).fill(KD.card))
                        }

                        // 按钮
                        VStack(spacing: 9) {
                            if live.done || live.ignored {
                                Button {
                                    store.restore(live)
                                    Haptic.success()
                                    pm.wrappedValue.dismiss()
                                } label: {
                                    bigLabel("撤销 · 放回待取", bg: KD.warn)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button { showPass = true } label: {
                                    bigLabel("出示取件码", bg: KD.accent)
                                }
                                .buttonStyle(.plain)
                            }

                            HStack(spacing: 9) {
                                if let ph = phoneNumber {
                                    Button { callPhone(ph) } label: {
                                        softLabel("拨打驿站", color: KD.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Button { openMap() } label: {
                                    softLabel("地图导航", color: KD.accent)
                                }
                                .buttonStyle(.plain)
                            }

                            HStack(spacing: 9) {
                                Button {
                                    UIPasteboard.general.string = live.code
                                    copied = true
                                    Haptic.tap()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                                } label: {
                                    softLabel(copied ? "已复制" : "复制取件码")
                                }
                                .buttonStyle(.plain)

                                if !live.done && !live.ignored {
                                    Button {
                                        store.markDone(live)
                                        Haptic.success()
                                        pm.wrappedValue.dismiss()
                                    } label: {
                                        softLabel("标记已取", color: KD.good)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Button {
                            store.delete(live)
                            Haptic.warning()
                            pm.wrappedValue.dismiss()
                        } label: {
                            Text("删除这条（以后不再出现）")
                                .font(.system(size: 12.5))
                                .foregroundColor(KD.danger)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("取件详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { pm.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .fullScreenCover(isPresented: $showPass) { PassView(package: live) }
    }

    private var hairline: some View {
        Rectangle().fill(KD.hair).frame(height: 1).padding(.leading, 46)
    }

    private func infoRow(_ icon: String, _ k: String, _ v: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(KD.sub)
                .frame(width: 22)
            Text(k)
                .font(.system(size: 13))
                .foregroundColor(KD.sub)
            Spacer()
            Text(v)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(KD.text)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    private func bigLabel(_ t: String, bg: Color) -> some View {
        Text(t)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 15).fill(bg))
            .shadow(color: bg.opacity(0.25), radius: 10, y: 4)
    }

    private func softLabel(_ t: String, color: Color = KD.text) -> some View {
        Text(t)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 14).fill(KD.card))
            .shadow(color: .black.opacity(0.04), radius: 4, y: 1)
    }

    private func fullDate(_ d: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        return df.string(from: d)
    }

    /// 从原始短信里找驿站电话（手机号或座机）
    private var phoneNumber: String? {
        let text = live.raw
        guard !text.isEmpty else { return nil }
        let pattern = "(?:1[3-9]\\d{9}|0\\d{2,3}-?\\d{7,8})"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [],
                                    range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range)
    }

    private func callPhone(_ p: String) {
        let digits = p.filter { $0.isNumber }
        if let url = URL(string: "tel://\(digits)") { UIApplication.shared.open(url) }
    }

    private func openMap() {
        let q = live.site.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "maps://?q=\(q)") { UIApplication.shared.open(url) }
    }
}

// MARK: - 全屏大字取件卡

struct PassView: View {
    let package: Package
    @Environment(\.presentationMode) private var pm
    @State private var savedBrightness: CGFloat?
    @State private var copied = false

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button { close() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black.opacity(0.55))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.black.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("已调至最亮")
                        .font(.system(size: 11))
                        .foregroundColor(.black.opacity(0.35))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer(minLength: 10)
                Text(package.code)
                    .font(.system(size: 78, weight: .heavy, design: .rounded))
                    .foregroundColor(.black)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.horizontal, 20)
                Text("\(package.carrier) · \(package.site)")
                    .font(.system(size: 13))
                    .foregroundColor(.black.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                Spacer(minLength: 10)

                HStack(spacing: 9) {
                    Button {
                        UIPasteboard.general.string = package.code
                        copied = true
                        Haptic.tap()
                    } label: {
                        Text(copied ? "已复制" : "复制")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.black.opacity(0.7))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 15).fill(Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Store.shared.markDone(package)
                        Haptic.success()
                        close()
                    } label: {
                        Text("标记已取")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 15).fill(KD.accent))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1.0
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            if let b = savedBrightness { UIScreen.main.brightness = b }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func close() {
        if let b = savedBrightness { UIScreen.main.brightness = b }
        UIApplication.shared.isIdleTimerDisabled = false
        pm.wrappedValue.dismiss()
    }
}

// MARK: - 已取

struct PickedView: View {
    @ObservedObject private var store = Store.shared

    var body: some View {
        ZStack {
            KD.bg.ignoresSafeArea()
            List {
                if store.picked.isEmpty {
                    emptyRow("checkmark.circle", "还没有已取的快递")
                }
                ForEach(Array(store.picked.enumerated()), id: \.element.id) { _, p in
                    StateRow(p: p, tint: KD.good, actionTitle: "撤销",
                             action: { store.restore(p) },
                             onDelete: { store.delete(p) })
                }
            }
            .listStyle(.plain)
            .hideListBackground()
            .padding(.top, 4)
        }
        .navigationTitle("已取 \(store.picked.count)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 已忽略

struct IgnoredView: View {
    @ObservedObject private var store = Store.shared

    var body: some View {
        ZStack {
            KD.bg.ignoresSafeArea()
            List {
                if store.ignored.isEmpty {
                    emptyRow("xmark.bin", "没有忽略的快递")
                }
                ForEach(Array(store.ignored.enumerated()), id: \.element.id) { _, p in
                    StateRow(p: p, tint: KD.accent, actionTitle: "恢复",
                             action: { store.restore(p) },
                             onDelete: { store.delete(p) })
                }
                if !store.ignored.isEmpty {
                    Text("忽略过的件不会再被短信重新导入，只有点「恢复」才会回到待取")
                        .font(.system(size: 11))
                        .foregroundColor(KD.sub)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .hideListBackground()
            .padding(.top, 4)
        }
        .navigationTitle("已忽略 \(store.ignored.count)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func emptyRow(_ icon: String, _ text: String) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icon).font(.system(size: 32)).foregroundColor(KD.dim)
        Text(text).font(.system(size: 13, weight: .medium)).foregroundColor(KD.sub)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 30)
    .listRowBackground(Color.clear)
}

private func commonRow(_ p: Package, tint: Color, actionTitle: String,
                       action: @escaping () -> Void) -> some View {
    HStack(spacing: 11) {
        VStack(alignment: .leading, spacing: 3) {
            Text(p.code)
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundColor(KD.text)
                .monospacedDigit()
            Text("\(p.carrier) · \(p.site)")
                .font(.system(size: 11))
                .foregroundColor(KD.sub)
                .lineLimit(1)
        }
        Spacer()
        Button { action(); Haptic.tap() } label: {
            Text(actionTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(tint)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(Capsule().fill(tint.opacity(0.12)))
        }
        .buttonStyle(.borderless)
    }
    .padding(.vertical, 5)
    .listRowBackground(KD.card)
    .listRowSeparatorTint(KD.hair)
}

// MARK: - 手动添加

struct AddView: View {
    @ObservedObject private var store = Store.shared
    @Environment(\.presentationMode) private var pm
    @State private var code = ""
    @State private var site = ""
    @State private var carrier = ""

    var body: some View {
        NavigationView {
            ZStack {
                KD.bg.ignoresSafeArea()
                List {
                    Section("取件码") {
                        TextField("例如 6-7-9486", text: $code)
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .autocapitalization(.allCharacters)
                            .disableAutocorrection(true)
                    }
                    Section("驿站 / 柜子") {
                        TextField("例如 菜鸟驿站(XX路店)", text: $site)
                    }
                    Section("承运商（可空）") {
                        TextField("例如 京东", text: $carrier)
                    }
                    Section {
                        Button("从剪贴板读取") {
                            if let s = UIPasteboard.general.string { parseClipboard(s) }
                        }
                    }
                }
                .hideListBackground()
                .listRowBackground(KD.card)
            }
            .navigationTitle("手动添加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { pm.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        if store.addManual(code: code, site: site, carrier: carrier) {
                            Haptic.success()
                            pm.wrappedValue.dismiss()
                        }
                    }
                    .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func parseClipboard(_ s: String) {
        if let p = Parser.parse(s, sender: "") {
            code = p.code; site = p.site; carrier = p.carrier
        } else {
            code = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

// MARK: - 代取清单

struct ShareListView: View {
    @ObservedObject private var store = Store.shared
    @Environment(\.presentationMode) private var pm
    @State private var showShare = false

    private var groups: [SiteGroup] {
        var order: [String] = []
        var map: [String: [Package]] = [:]
        for p in store.active {
            if map[p.site] == nil { order.append(p.site) }
            map[p.site, default: []].append(p)
        }
        return order.map { SiteGroup(site: $0, items: map[$0]!.sorted { $0.arrivedAt > $1.arrivedAt }) }
    }

    private var text: String {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        var lines = ["【取件清单】共 \(store.active.count) 件（\(df.string(from: Date()))）"]
        for g in groups {
            lines.append("")
            lines.append("\(g.site)（\(g.items.count) 件）")
            for p in g.items { lines.append("· \(p.code)  \(p.carrier)") }
        }
        if store.active.isEmpty { lines.append("暂无待取快递") }
        return lines.joined(separator: "\n")
    }

    private func shareItems() -> [Any] {
        if #available(iOS 16.0, *) {
            let renderer = ImageRenderer(content: ShareCardView(groups: groups, total: store.active.count))
            renderer.scale = 3
            if let img = renderer.uiImage { return [img, text] }
        }
        return [text]
    }

    var body: some View {
        NavigationView {
            ZStack {
                KD.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("把这张清单发给家人或朋友，代取时照着拿就行。")
                            .font(.system(size: 12.5))
                            .foregroundColor(KD.sub)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("【取件清单】共 \(store.active.count) 件")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(KD.text)
                            ForEach(Array(groups.enumerated()), id: \.element.id) { _, g in
                                ShareGroupView(group: g)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 20).fill(KD.card))
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)

                        HStack(spacing: 9) {
                            Button {
                                UIPasteboard.general.string = text
                                Haptic.success()
                            } label: {
                                Text("复制清单")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(KD.text)
                                    .frame(maxWidth: .infinity).frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(KD.card))
                            }
                            .buttonStyle(.plain)

                            Button { showShare = true } label: {
                                Text("发送给家人")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity).frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(KD.accent))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("代取清单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { pm.wrappedValue.dismiss() }
                }
            }
            .sheet(isPresented: $showShare) { ShareSheet(items: shareItems()) }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - 清单卡片（用于导出图片）

struct ShareCardView: View {
    let groups: [SiteGroup]
    let total: Int

    private var dateText: String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df.string(from: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("取件清单")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundColor(.black)
                Spacer()
                Text("共 \(total) 件")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.gray)
            }

            Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)

            ForEach(Array(groups.enumerated()), id: \.element.id) { _, g in
                VStack(alignment: .leading, spacing: 6) {
                    Text(g.site)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.gray)
                    ForEach(Array(g.items.enumerated()), id: \.element.id) { _, p in
                        HStack(spacing: 10) {
                            Text(p.code)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                                .monospacedDigit()
                            Text(p.carrier)
                                .font(.system(size: 12))
                                .foregroundColor(.gray)
                            Spacer()
                        }
                    }
                }
                .padding(.top, 2)
            }

            Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
            Text(dateText + " · 取件 KuaiDi")
                .font(.system(size: 11))
                .foregroundColor(.gray)
        }
        .padding(24)
        .frame(width: 620, alignment: .leading)
        .background(Color.white)
    }
}

// MARK: - 设置

struct SettingsView: View {
    @Environment(\.presentationMode) private var pm

    private var appVersionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v)（build \(b)）"
    }
    @State private var voice = KDSettings.voice
    @State private var live = KDSettings.live
    @State private var haptic = KDSettings.haptic
    @State private var code = KDSettings.code
    @State private var showClear = false

    var body: some View {
        NavigationView {
            ZStack {
                KD.bg.ignoresSafeArea()
                List {
                    Section("功能") {
                        Toggle("语音播报新快递", isOn: $voice)
                            .onChange(of: voice) { v in
                                KDSettings.voice = v
                                if v { Speaker.shared.speak("语音播报已打开") }
                            }
                        Toggle("灵动岛 / 锁屏常驻", isOn: $live)
                            .onChange(of: live) { v in
                                KDSettings.live = v
                                if !v { LiveActivityController.shared.end() }
                                else { Store.shared.save() }
                            }
                        Toggle("震动反馈", isOn: $haptic)
                            .onChange(of: haptic) { v in KDSettings.haptic = v }
                        Toggle("验证码识别通知", isOn: $code)
                            .onChange(of: code) { v in KDSettings.code = v }
                    }

                    Section("灵动岛") {
                        HStack {
                            Text("状态")
                            Spacer()
                            Text(LiveActivityController.shared.statusText)
                                .foregroundColor(KD.sub)
                        }
                        Button {
                            let a = Store.shared.active
                            LiveActivityController.shared.restart(
                                count: a.count,
                                stale: a.filter { $0.isStale }.count,
                                code: a.first?.code ?? "",
                                site: a.first?.site ?? "",
                                arrivedAt: a.first?.arrivedAt ?? Date())
                            Haptic.success()
                        } label: {
                            Text("重新挂到灵动岛").foregroundColor(KD.accent)
                        }
                        Text("岛上不显示时：先确认 系统设置 → 实时活动 与「取件」都开着，再点上面的按钮重挂一次。")
                            .font(.system(size: 11))
                            .foregroundColor(KD.sub)
                    }

                    Section("数据") {
                        Button(role: .destructive) {
                            showClear = true
                        } label: {
                            Text("删除所有待取件（清测试数据）")
                        }
                        Text("只删当前待取的件；删过的件以后不会再被短信导入。")
                            .font(.system(size: 11))
                            .foregroundColor(KD.sub)
                    }

                    Section("关于") {
                        HStack {
                            Text("版本")
                            Spacer()
                            Text(appVersionText).foregroundColor(KD.sub)
                        }
                        HStack {
                            Text("数据目录")
                            Spacer()
                            Text("/var/mobile/Library/KuaiDi")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(KD.sub)
                        }
                    }
                }
                .hideListBackground()
                .listRowBackground(KD.card)
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { pm.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .alert("删除所有待取件？", isPresented: $showClear) {
            Button("全部删除", role: .destructive) {
                for p in Store.shared.active { Store.shared.delete(p) }
                Haptic.warning()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后这些件不会再从短信里导入，也不会出现在列表和统计里。")
        }
    }
}


// MARK: - 独立小组件（避免 ForEach 里出现不透明返回值）

struct FilterChip: View {
    let text: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptic.tap()
            withAnimation(.easeInOut(duration: 0.15)) { action() }
        } label: {
            Text(text)
                .font(.system(size: 12, weight: on ? .semibold : .regular))
                .foregroundColor(on ? .white : KD.chipTxt)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(on ? KD.accent : KD.card))
                .shadow(color: .black.opacity(on ? 0.12 : 0.04), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
    }
}

struct PackageCard: View {
    let p: Package
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            PackageRow(p: p)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(KD.card))
                .shadow(color: .black.opacity(0.04), radius: 5, y: 1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
        .buttonStyle(.plain)
    }
}

struct GridCell: View {
    let p: Package
    let shortName: String
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            VStack(spacing: 3) {
                Text(p.code)
                    .font(.system(size: p.code.count > 7 ? 14 : 16.5, weight: .bold, design: .rounded))
                    .foregroundColor(KD.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(shortName)
                    .font(.system(size: 9))
                    .foregroundColor(KD.sub)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(p.isStale ? KD.warn.opacity(0.10) : KD.card)
            )
            .overlay(alignment: .topTrailing) {
                if p.isStale {
                    Circle().fill(KD.warn).frame(width: 5, height: 5).padding(7)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct SiteSectionView: View {
    let group: SiteGroup
    let isOpen: Bool
    let onToggle: () -> Void
    let onTap: (Package) -> Void
    let onDone: (Package) -> Void
    let onIgnore: (Package) -> Void
    let onDelete: (Package) -> Void

    private var shown: [Package] {
        isOpen ? group.items : Array(group.items.prefix(2))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(group.site)
                    .font(.system(size: 11.5))
                    .foregroundColor(KD.sub)
                    .lineLimit(1)
                Spacer()
                Text("\(group.items.count)")
                    .font(.system(size: 11.5))
                    .foregroundColor(KD.dim)
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 7)

            ForEach(Array(shown.enumerated()), id: \.element.id) { _, p in
                PackageCard(p: p) { onTap(p) }
                    .contextMenu {
                        Button { onDone(p) } label: {
                            Label("标记已取", systemImage: "checkmark.circle")
                        }
                        Button { onIgnore(p) } label: {
                            Label("忽略", systemImage: "xmark.bin")
                        }
                        Button(role: .destructive) { onDelete(p) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
            }

            if group.items.count > 2 && !isOpen {
                Button {
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.2)) { onToggle() }
                } label: {
                    Text("展开其余 \(group.items.count - 2) 件")
                        .font(.system(size: 12))
                        .foregroundColor(KD.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 14).fill(KD.card))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            if group.items.count > 2 && isOpen {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { onToggle() }
                } label: {
                    Text("收起")
                        .font(.system(size: 12))
                        .foregroundColor(KD.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 4)
            }
        }
    }
}

struct StateRow: View {
    let p: Package
    let tint: Color
    let actionTitle: String
    let action: () -> Void
    var onDelete: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 11) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.code)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundColor(KD.text)
                    .monospacedDigit()
                Text("\(p.carrier) · \(p.site)")
                    .font(.system(size: 11))
                    .foregroundColor(KD.sub)
                    .lineLimit(1)
            }
            Spacer()
            Button { action(); Haptic.tap() } label: {
                Text(actionTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(tint)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(Capsule().fill(tint.opacity(0.12)))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 5)
        .listRowBackground(KD.card)
        .listRowSeparatorTint(KD.hair)
        .swipeActions(edge: .leading) {
            if let del = onDelete {
                Button(role: .destructive) { del() } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }
}

struct ShareGroupView: View {
    let group: SiteGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.site)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(KD.sub)
            ForEach(Array(group.items.enumerated()), id: \.element.id) { _, p in
                HStack(spacing: 8) {
                    Text("·").foregroundColor(KD.dim)
                    Text(p.code)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(KD.text)
                        .monospacedDigit()
                    Text(p.carrier)
                        .font(.system(size: 11))
                        .foregroundColor(KD.sub)
                }
            }
        }
        .padding(.top, 2)
    }
}
