import Foundation

public struct Target: Equatable, Sendable {
    public var role: String
    public var label: String
    public var isSecure: Bool

    public init(role: String, label: String, isSecure: Bool = false) {
        self.role = role
        self.label = label
        self.isSecure = isSecure
    }

    var isWriting: Bool { role.hasPrefix("text") || role == "combobox" }
}

public struct Front: Equatable, Sendable {
    public var app: String
    public var bundleID: String
    public var focused: Target?

    public init(app: String, bundleID: String, focused: Target? = nil) {
        self.app = app
        self.bundleID = bundleID
        self.focused = focused
    }
}

public struct Element: Equatable, Sendable {
    public var id: Int
    public var target: Target
    public var value: String
    public var isFocused: Bool
    public var isEnabled: Bool

    public init(
        id: Int, target: Target, value: String = "", isFocused: Bool = false, isEnabled: Bool = true
    ) {
        self.id = id
        self.target = target
        self.value = value
        self.isFocused = isFocused
        self.isEnabled = isEnabled
    }

    public var line: String {
        var parts = ["[\(id)]", target.role]
        if !target.label.isEmpty { parts.append(Element.quoted(target.label, limit: 120)) }
        if target.isSecure {
            parts.append("password")
        } else if !value.isEmpty, value != target.label {
            parts.append("value=" + Element.quoted(value, limit: 400))
        }
        if isFocused { parts.append("focused") }
        if !isEnabled { parts.append("disabled") }
        return parts.joined(separator: " ")
    }

    private static func quoted(_ text: String, limit: Int) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\"", with: "'")
        return "\"" + (flat.count > limit ? flat.prefix(limit) + "..." : flat) + "\""
    }
}

public struct Picture: Equatable, Sendable {
    public var jpeg: Data
    public var width: Int
    public var height: Int

    public init(jpeg: Data, width: Int, height: Int) {
        self.jpeg = jpeg
        self.width = width
        self.height = height
    }
}

public struct ScreenState: Equatable, Sendable {
    public var front: Front
    public var window: String
    public var elements: [Element]
    public var isCut: Bool
    public var picture: Picture?

    public init(
        front: Front, window: String = "", elements: [Element] = [], isCut: Bool = false,
        picture: Picture? = nil
    ) {
        self.front = front
        self.window = window
        self.elements = elements
        self.isCut = isCut
        self.picture = picture
    }

    public var text: String {
        var lines = ["<screen>", "In front: \(front.app)" + (window.isEmpty ? "" : ", window \"\(window)\"")]
        lines += elements.map(\.line)
        if elements.isEmpty { lines.append("(this app lists no elements: ask for a picture)") }
        if isCut { lines.append("(more elements exist: scroll or narrow down to see them)") }
        if let picture { lines.append("Picture: \(picture.width)x\(picture.height), whole display") }
        lines.append("</screen>")
        return lines.joined(separator: "\n")
    }
}
