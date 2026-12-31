import Foundation

struct Parsed {
    let code: String
    let carrier: String
    let site: String
    let text: String
}

enum Parser {
    // MARK: 承运商（快递公司优先，平台/驿站次之）
    private static let carrierTable: [(String, String)] = [
        ("中通", "中通"), ("圆通", "圆通"), ("申通", "申通"), ("韵达", "韵达"),
        ("顺丰", "顺丰"), ("京东", "京东"), ("邮政", "邮政"), ("EMS", "EMS"),
        ("极兔", "极兔"), ("德邦", "德邦"),
        ("丰巢", "丰巢"), ("菜鸟", "菜鸟"), ("拼多多", "拼多多"),
        ("天猫", "天猫"), ("淘宝", "淘宝"), ("美团", "美团"),
        ("盒马", "盒马"), ("多多买菜", "多多买菜")
    ]

    private static let keywords = ["快递", "包裹", "快件", "取件", "取货", "驿站",
                                   "快递柜", "智能柜", "丰巢", "开柜", "代收", "签收", "投递", "提货", "邮件"]

    // 取件码形态：1~3 位数字开头，后面 1~3 段 -数字（如 3-6-8800、12-3-4567）
    private static let codeGroup = "[0-9]{1,3}(?:-[0-9]{1,4}){1,3}"
    // 纯数字码（丰巢/京东柜/顺丰柜 4~8 位），前后不能再连数字，防截取电话/单号片段
    private static let digitGroup = "(?<![0-9])([0-9]{4,8})(?![0-9])"
    // 字母数字码（如 A1234、B8K2P6），必须含数字（sanitize 里校验）
    private static let alnumGroup = "(?<![0-9A-Za-z])([A-Za-z][0-9A-Za-z]{3,9})(?![0-9A-Za-z])"
    private static let codeWord = "(?:取件码|取货码|提货码|提取码|领取码|开柜码|取件号|取货号|提货号|取件密码|开柜密码)"

    private static let codeRes: [NSRegularExpression] = {
        let pats = [
            // 1~3. 明确「取件码」上下文：连字符码 / 纯数字 / 字母数字
            codeWord + "[^0-9A-Za-z]{0,8}(" + codeGroup + ")",
            codeWord + "[^0-9A-Za-z]{0,8}" + digitGroup,
            codeWord + "[^0-9A-Za-z]{0,8}" + alnumGroup,
            // 4~5. 「凭/用 X 取件」上下文
            "[凭用]\\s*(" + codeGroup + ")",
            "[凭用]\\s*" + digitGroup + "(?=[^0-9]{0,6}(?:取件|取货|开柜|领取|提货))",
            // 6. 快递柜「密码/口令」上下文（丰巢等）
            "(?:密码|口令)[^0-9A-Za-z]{0,6}" + digitGroup,
            // 7. 兜底：任意连字符码（sanitize 里收紧，防日期/电话片段误报）
            "(?<![0-9-])(" + codeGroup + ")(?![0-9-])"
        ]
        return pats.compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
    }()

    private static let siteRes: [NSRegularExpression] = {
        let pats = [
            "(?:请到|已到|送到|到)\\s*([^，。；,;\\s]{2,26}?店)",
            "(?:请到|已到|送到|到)\\s*([^，。；,;\\s]{2,22}?(?:驿站|快递柜|智能柜|服务点|代收点|便利店|超市|门卫|物业|服务站|服务中心|商店|小卖部|快递点))",
        ]
        return pats.compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
    }()

    private static let bracketRe = try! NSRegularExpression(pattern: "【([^】]{2,14})】", options: [])

    // MARK: 主入口

    static func parse(_ raw: String, sender: String) -> Parsed? {
        let text = normalize(raw)
        guard text.count >= 4 else { return nil }

        let joined = text + " " + sender
        guard keywords.contains(where: { joined.contains($0) }) else { return nil }

        guard let finalCode = extractCode(text) else { return nil }

        var carrier = ""
        for (k, v) in carrierTable where joined.lowercased().contains(k.lowercased()) {
            carrier = v
            break
        }

        var site = ""
        for re in siteRes {
            if let v = firstGroup(re, text) {
                let s = cleanSite(v)
                if s.count >= 2 { site = s; break }
            }
        }
        if site.isEmpty {
            if let b = firstGroup(bracketRe, text) {
                site = cleanSite(b)
            }
        }
        if site.isEmpty { site = carrier.isEmpty ? "快递" : carrier }

        return Parsed(code: finalCode, carrier: carrier.isEmpty ? "快递" : carrier,
                      site: site, text: text)
    }

    // MARK: 提取取件码

    private static func extractCode(_ text: String) -> String? {
        for (i, re) in codeRes.enumerated() {
            let isBare = (i == codeRes.count - 1)   // 最后一条是无上下文兜底
            let ns = text as NSString
            let matches = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
            for m in matches where m.numberOfRanges > 1 {
                let r = m.range(at: 1)
                if r.location == NSNotFound { continue }
                if let ok = sanitizeCode(ns.substring(with: r), bare: isBare) { return ok }
            }
        }
        return nil
    }

    private static func sanitizeCode(_ s: String, bare: Bool = false) -> String? {
        var c = s.trimmingCharacters(in: .whitespacesAndNewlines)
        c = c.replacingOccurrences(of: " ", with: "")
        c = c.trimmingCharacters(in: CharacterSet(charactersIn: "-—"))
        guard c.count >= 3, c.count <= 12 else { return nil }
        guard c.rangeOfCharacter(from: .decimalDigits) != nil else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        guard c.rangeOfCharacter(from: allowed.inverted) == nil else { return nil }
        if c.count == 11 && c.allSatisfy({ $0.isNumber }) { return nil } // 手机号
        if bare {
            // 无上下文兜底收紧：两段且像日期（12-31）/金额的不要
            let seg = c.split(separator: "-").compactMap { Int($0) }
            if seg.count == 2, seg[0] <= 12, seg[1] <= 31 { return nil }
            if seg.count >= 2, seg.allSatisfy({ $0 <= 31 }), seg[0] <= 12 { return nil }
        }
        return c.uppercased()
    }

    // MARK: 工具

    private static func normalize(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars {
            if u.value >= 0xFF01 && u.value <= 0xFF5E {
                out.unicodeScalars.append(UnicodeScalar(u.value - 0xFEE0)!)
            } else if u.value == 0x3000 {
                out.append(" ")
            } else if u.value == 0x200B || u.value == 0xFEFF {
                continue
            } else if u.value == 0x000A || u.value == 0x000D {
                out.append(" ")
            } else {
                out.unicodeScalars.append(u)
            }
        }
        while out.contains("  ") { out = out.replacingOccurrences(of: "  ", with: " ") }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstGroup(_ re: NSRegularExpression, _ s: String) -> String? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        let r = m.range(at: 1)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }

    private static func cleanSite(_ s: String) -> String {
        var v = s.trimmingCharacters(in: .whitespacesAndNewlines)
        v = v.replacingOccurrences(of: "：", with: "")
        v = v.replacingOccurrences(of: ":", with: "")
        let dropPrefix = ["您的包裹", "您的快件", "您的快递", "您的邮件", "包裹", "快件", "快递"]
        for p in dropPrefix where v.hasPrefix(p) {
            v = String(v.dropFirst(p.count))
        }
        let dropTail = ["请凭", "请于", "凭取件码", "取件码", "请联系", "取件", "领取"]
        for t in dropTail where v.hasSuffix(t) {
            v = String(v.dropLast(t.count))
        }
        return v.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 验证码

    private static let verifyRes: [NSRegularExpression] = {
        let pats = [
            "(?:验证码|校验码|动态码|短信码|确认码|安全码)[^0-9]{0,10}(?<![0-9])([0-9]{4,8})(?![0-9])",
            "(?<![0-9])([0-9]{4,8})(?![0-9])[^0-9]{0,10}(?:验证码|校验码|动态码)"
        ]
        return pats.compactMap { try? NSRegularExpression(pattern: $0, options: []) }
    }()

    /// 识别短信验证码；取件短信不算验证码。只返回码本身，不存全文。
    static func verificationCode(_ raw: String, sender: String) -> String? {
        let text = normalize(raw)
        guard text.contains("验证码") || text.contains("校验码") || text.contains("动态码")
                || text.contains("短信码") || text.contains("确认码") else { return nil }
        if text.contains("取件码") || text.contains("取货码") { return nil }
        for re in verifyRes {
            if let v = firstGroup(re, text), v.count >= 4, v.count <= 8 { return v }
        }
        return nil
    }
}