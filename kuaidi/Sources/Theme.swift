import SwiftUI
import UIKit
import AVFoundation

// MARK: - 自适应配色（浅色 = 极简白，深色 = 极简石墨）

enum KD {
    static func dyn(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    static let bg      = dyn(UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1), .black)
    static let card    = dyn(.white, UIColor(red: 0.078, green: 0.082, blue: 0.102, alpha: 1))
    static let card2   = dyn(UIColor(red: 0.965, green: 0.965, blue: 0.976, alpha: 1),
                             UIColor(red: 0.11, green: 0.114, blue: 0.137, alpha: 1))
    static let text    = dyn(UIColor(red: 0.067, green: 0.067, blue: 0.078, alpha: 1), .white)
    static let sub     = dyn(UIColor(red: 0.541, green: 0.541, blue: 0.576, alpha: 1),
                             UIColor(red: 0.604, green: 0.604, blue: 0.639, alpha: 1))
    static let hair    = dyn(UIColor(red: 0.937, green: 0.937, blue: 0.953, alpha: 1),
                             UIColor(red: 0.133, green: 0.137, blue: 0.165, alpha: 1))
    static let accent  = Color(red: 0.039, green: 0.518, blue: 1.0)      // #0A84FF
    static let warn    = Color(red: 1.0, green: 0.624, blue: 0.039)      // #FF9F0A
    static let good    = Color(red: 0.204, green: 0.780, blue: 0.349)    // #34C759
    static let danger  = Color(red: 1.0, green: 0.231, blue: 0.188)      // #FF3B30
    static let chip    = dyn(UIColor(red: 0.933, green: 0.937, blue: 0.961, alpha: 1),
                             UIColor(red: 0.122, green: 0.125, blue: 0.152, alpha: 1))
    static let chipTxt = dyn(UIColor(red: 0.42, green: 0.42, blue: 0.475, alpha: 1),
                             UIColor(red: 0.647, green: 0.647, blue: 0.694, alpha: 1))
    static let dim     = dyn(UIColor(red: 0.769, green: 0.769, blue: 0.8, alpha: 1),
                             UIColor(red: 0.29, green: 0.294, blue: 0.333, alpha: 1))
}

/// 白卡 + 轻阴影
struct CardBG: ViewModifier {
    var radius: CGFloat = 20
    var padded: Bool = true

    func body(content: Content) -> some View {
        content
            .padding(padded ? 16 : 0)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(KD.card)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 6, x: 0, y: 1)
    }
}

extension View {
    func card(radius: CGFloat = 20, padded: Bool = true) -> some View {
        modifier(CardBG(radius: radius, padded: padded))
    }

    @ViewBuilder func hideListBackground() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}

// MARK: - 触觉

enum Haptic {
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let g = UIImpactFeedbackGenerator(style: style)
        g.prepare()
        g.impactOccurred()
    }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - 时间文案

func kdAge(_ d: Date) -> String {
    let s = Date().timeIntervalSince(d)
    if s < 60 { return "刚刚" }
    if s < 3600 { return "\(Int(s / 60)) 分钟" }
    if s < 86400 { return "\(Int(s / 3600)) 小时" }
    return "\(Int(s / 86400)) 天"
}

func ageText(_ d: Date) -> String { kdAge(d) }

/// 按驿站分组（SwiftUI 的 ForEach 需要 Identifiable，元组不支持 KeyPath）
struct SiteGroup: Identifiable {
    var id: String { site }
    let site: String
    let items: [Package]
}

struct SiteCount: Identifiable {
    var id: String { site }
    let site: String
    let count: Int
}

/// "2.4 小时" / "26.1 小时" / "1.2 天"
func kdStay(_ d: Date) -> String {
    let h = Date().timeIntervalSince(d) / 3600
    if h < 1 { return "\(max(1, Int(h * 60))) 分钟" }
    if h < 24 { return String(format: "%.1f 小时", h) }
    return String(format: "%.1f 天", h / 24)
}

// MARK: - 分享面板

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // 越狱环境下生成 AirDrop 图标会 CoreImage 崩溃，直接排除
        vc.excludedActivityTypes = [.airDrop]
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - 语音播报

final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    /// 把取件码念得像人话：6-7-9486 → "6 7 9 4 8 6"
    private func spokenCode(_ code: String) -> String {
        var parts: [String] = []
        for ch in code {
            if ch == "-" || ch == " " { parts.append(" ") }
            else if ch.isLetter { parts.append(String(ch)) }
            else if ch.isNumber { parts.append(String(ch)) }
        }
        return parts.joined()
    }

    func announce(code: String, site: String) {
        guard KDSettings.voice else { return }
        speak("新快递到了，\(site)，取件码 \(spokenCode(code))")
    }

    func speak(_ text: String) {
        guard KDSettings.voice else { return }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.48
        u.pitchMultiplier = 1.0
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}
