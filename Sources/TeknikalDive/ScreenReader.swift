import ApplicationServices
import DiveCore

struct ScreenReader {
    struct Found {
        let node: AXNode
        let target: Target
    }

    private static let mostElements = 260
    private static let mostNodes = 3500
    private static let holders: Set<String> = ["button", "link", "row", "cell", "menuitem", "menubutton", "popup", "tab"]

    private(set) var found: [Found] = []
    private(set) var isCut = false
    private var visited = 0
    private let deadline: Date

    init(within seconds: TimeInterval) { deadline = Date().addingTimeInterval(seconds) }

    var isThin: Bool { found.count < 12 || isCut && found.count < 40 }

    mutating func read(app: AXUIElement, window: AXUIElement?) {
        if let window, let node = AXNode(window) { walk(node, within: node.frame, isInside: false) }
        guard let bar = AXNode.child(app, kAXMenuBarAttribute), let menus = AXNode(bar)?.children else { return }
        for menu in menus.dropFirst().compactMap(AXNode.init) {
            keep(menu, "menu", menu.title)
            let isOpen = AXNode.attribute(menu.element, kAXSelectedAttribute) as? Bool ?? false
            guard isOpen, let list = menu.children.first.flatMap(AXNode.init) else { continue }
            for item in list.children.compactMap(AXNode.init) where !item.title.isEmpty {
                keep(item, "menuitem", item.title)
            }
        }
    }

    static func target(_ node: AXNode) -> Target {
        let kind = node.kind ?? node.role.replacingOccurrences(of: "AX", with: "").lowercased()
        return Target(role: kind, label: label(node, kind), isSecure: node.isSecure)
    }

    static func focused(_ app: AXUIElement) -> Target? {
        AXNode.child(app, kAXFocusedUIElementAttribute).flatMap(AXNode.init).map(target)
    }

    private mutating func walk(_ node: AXNode, within visible: CGRect, isInside: Bool) {
        visited += 1
        guard visited < ScreenReader.mostNodes, found.count < ScreenReader.mostElements, Date() < deadline else {
            isCut = true
            return
        }
        if !node.frame.isEmpty, !visible.isEmpty, !node.frame.intersects(visible) { return }
        var inside = isInside
        if let kind = node.kind {
            let label = ScreenReader.label(node, kind)
            let isPlain = kind == "text" || kind == "image" || kind == "heading"
            if isPlain ? !inside && !label.isEmpty : !(inside && kind == "cell") { keep(node, kind, label) }
            if ScreenReader.holders.contains(kind) { inside = true }
        }
        for child in node.children {
            guard let next = AXNode(child) else { continue }
            walk(next, within: visible, isInside: inside)
        }
    }

    private mutating func keep(_ node: AXNode, _ kind: String, _ label: String) {
        found.append(Found(node: node, target: Target(role: kind, label: label, isSecure: node.isSecure)))
    }

    private static func label(_ node: AXNode, _ kind: String) -> String {
        if !node.title.isEmpty { return node.title }
        if !node.about.isEmpty { return node.about }
        if kind == "text" || kind == "heading" { return node.value }
        guard holders.contains(kind) else { return "" }
        var words: [String] = []
        gather(node, &words, depth: 0)
        return words.joined(separator: " ")
    }

    private static func gather(_ node: AXNode, _ words: inout [String], depth: Int) {
        guard depth < 5, words.count < 6 else { return }
        for child in node.children.prefix(12).compactMap(AXNode.init) {
            let isText = child.role == kAXStaticTextRole
            let text = [isText ? child.value : "", child.title, child.about].first { !$0.isEmpty } ?? ""
            if text.isEmpty { gather(child, &words, depth: depth + 1) } else { words.append(text) }
        }
    }
}
