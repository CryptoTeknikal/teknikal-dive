import Foundation

public struct AskFirst: Sendable {
    private let platform: Platform

    public init(on platform: Platform = .current) { self.platform = platform }

    public func reason(for step: Step, target: Target?, front: Front) -> String? {
        if let ask = step.ask { return ask }
        if step.isPointed { return clickReason(target) }
        if step.kind == .hotkey { return hotkeyReason(step, target) }
        guard step.kind == .type || step.kind == .key else { return nil }
        if let combo = KeyCombo(step.text ?? "", on: platform), step.kind == .key, let reason = keyReason(combo, front) {
            return reason
        }
        return step.pressesReturn ? returnReason(step, front) : nil
    }

    private func clickReason(_ target: Target?) -> String? {
        guard let target, !AskFirst.quietRoles.contains(target.role) else { return nil }
        let words = AskFirst.words(target.label)
        guard words.count <= 6, isRisky(words) else { return nil }
        return "Click \"\(target.label)\""
    }

    private func hotkeyReason(_ step: Step, _ target: Target?) -> String? {
        guard let target, isRisky(AskFirst.words(target.label)) else { return nil }
        return Narration.of(step, target)
    }

    private func keyReason(_ combo: KeyCombo, _ front: Front) -> String? {
        if platform.sends(combo, front) { return "Send or submit in \(front.app)" }
        return platform.deletes(combo, front) ? "Delete in \(front.app)" : nil
    }

    private func isRisky(_ words: [String]) -> Bool {
        words.contains { AskFirst.risky.contains($0) || platform.risky.contains($0) }
    }

    private func returnReason(_ step: Step, _ front: Front) -> String? {
        if step.kind == .key, KeyCombo(step.text ?? "")?.modifiers.contains(.shift) == true { return nil }
        if let focused = front.focused {
            if AskFirst.isSearch(focused) { return nil }
            if focused.role == "button" { return clickReason(focused) }
        }
        if platform.messengers.contains(front.bundleID) { return "Send in \(front.app)" }
        guard platform.browsers.contains(front.bundleID) else { return nil }
        guard let focused = front.focused else { return "Press Return in \(front.app)" }
        return focused.isWriting ? "Send or submit in \(front.app)" : nil
    }

    static func isSearch(_ target: Target) -> Bool {
        target.role == "searchfield" || !searchWords.isDisjoint(with: words(target.label))
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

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
