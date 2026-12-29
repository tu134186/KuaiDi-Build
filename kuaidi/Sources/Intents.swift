import Foundation
import AppIntents

/// Siri / 快捷指令：「还有几件快递」
@available(iOS 16.0, *)
struct KDCountIntent: AppIntent {
    static var title: LocalizedStringResource = "查待取快递"
    static var description = IntentDescription("播报还有几件快递没取，最近一件的取件码")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let items = SharedStore.read().filter { !$0.done && !$0.ignored }
            .sorted { $0.arrivedAt > $1.arrivedAt }
        guard !items.isEmpty else {
            return .result(dialog: "现在没有待取的快递")
        }
        var parts: [String] = ["还有 \(items.count) 件快递没取"]
        for p in items.prefix(3) {
            parts.append("\(p.site)，取件码 \(p.code)")
        }
        return .result(dialog: IntentDialog(stringLiteral: parts.joined(separator: "，")))
    }
}

@available(iOS 16.0, *)
struct KDShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: KDCountIntent(),
                    phrases: ["用\(.applicationName)查有几个快递",
                              "\(.applicationName)还有几件快递"],
                    shortTitle: "查待取快递",
                    systemImageName: "shippingbox.fill")
    }
}
