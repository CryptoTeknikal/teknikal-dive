import Foundation

public struct AskFirst: Sendable {
    public init() {}

    public func reason(for step: Step, target: Target?, front: Front) -> String? {
        if let ask = step.ask { return ask }
        if step.isPointed { return clickReason(target) }
        if step.kind == .hotkey { return hotkeyReason(step, target) }
        guard step.kind == .type || step.kind == .key else { return nil }
        if let combo = KeyCombo(step.text ?? ""), step.kind == .key, let reason = keyReason(combo, front) {
            return reason
        }
        return step.pressesReturn ? returnReason(step, front) : nil
    }

    private func clickReason(_ target: Target?) -> String? {
        guard let target, !AskFirst.quietRoles.contains(target.role) else { return nil }
        let words = AskFirst.words(target.label)
        guard words.count <= 6, words.contains(where: AskFirst.risky.contains) else { return nil }
        return "Click \"\(target.label)\""
    }

    private func hotkeyReason(_ step: Step, _ target: Target?) -> String? {
        guard let target, AskFirst.words(target.label).contains(where: AskFirst.risky.contains) else { return nil }
        return Narration.of(step, target)
    }

    private func keyReason(_ combo: KeyCombo, _ front: Front) -> String? {
        if combo.key == .returnKey, combo.modifiers.contains(.command) { return "Send or submit in \(front.app)" }
        guard combo.key == .delete, combo.modifiers.contains(.command) else { return nil }
        let empties = combo.modifiers.contains(.shift)
        return front.bundleID == "com.apple.finder" || empties ? "Delete in \(front.app)" : nil
    }

    private func returnReason(_ step: Step, _ front: Front) -> String? {
        if step.kind == .key, KeyCombo(step.text ?? "")?.modifiers.contains(.shift) == true { return nil }
        if let focused = front.focused {
            if AskFirst.isSearch(focused) { return nil }
            if focused.role == "button" { return clickReason(focused) }
        }
        if AskFirst.messengers.contains(front.bundleID) { return "Send in \(front.app)" }
        guard AskFirst.browsers.contains(front.bundleID) else { return nil }
        guard let focused = front.focused else { return "Press Return in \(front.app)" }
        return focused.role.hasPrefix("text") || focused.role == "combobox"
            ? "Send or submit in \(front.app)" : nil
    }

    static func isSearch(_ target: Target) -> Bool {
        target.role == "searchfield" || !searchWords.isDisjoint(with: words(target.label))
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    public static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "company.thebrowser.dia", "org.mozilla.firefox", "com.brave.Browser", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "app.zen-browser.zen", "com.openai.atlas",
    ]

    static let messengers: Set<String> = [
        "net.whatsapp.WhatsApp", "desktop.WhatsApp", "ru.keepcoder.Telegram", "org.telegram.desktop",
        "com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.teams2",
        "com.apple.mail", "com.microsoft.Outlook", "jp.naver.line.mac", "org.whispersystems.signal-desktop",
        "com.facebook.archon", "us.zoom.xos",
    ]

    static let quietRoles: Set<String> = ["row", "cell", "text", "textfield", "textarea", "searchfield", "image"]

    static let searchWords: Set<String> = [
        "search", "cari", "telusuri", "pencarian", "address", "alamat", "url", "find", "filter",
    ]

    static let risky: Set<String> = [
        "send", "kirim", "kirimkan", "post", "posting", "publish", "terbitkan", "tweet", "share", "bagikan",
        "delete", "hapus", "remove", "erase", "buang", "trash", "uninstall", "reset",
        "pay", "bayar", "buy", "beli", "sell", "jual", "order", "checkout", "purchase", "subscribe",
        "transfer", "withdraw", "tarik", "submit", "confirm", "konfirmasi", "approve", "setujui", "authorize",
    ]
}
