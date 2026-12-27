import ApplicationServices
import DiveCore

struct AXNode {
    let element: AXUIElement
    let role: String
    let subrole: String
    let title: String
    let about: String
    let value: String
    let frame: CGRect
    let isEnabled: Bool
    let isFocused: Bool
    let children: [AXUIElement]

    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute,
        kAXPositionAttribute, kAXSizeAttribute, kAXEnabledAttribute, kAXFocusedAttribute, kAXChildrenAttribute,
        kAXPlaceholderValueAttribute, kAXHelpAttribute, kAXVisibleRowsAttribute,
    ]

    init?(_ element: AXUIElement) {
        var copied: CFArray?
        let names = AXNode.attributes as CFArray
        guard AXUIElementCopyMultipleAttributeValues(element, names, [], &copied) == .success,
            let values = copied as? [AnyObject], values.count == AXNode.attributes.count,
            let role = values[0] as? String
        else { return nil }
        func text(_ index: Int) -> String { (values[index] as? String) ?? "" }
        self.element = element
        self.role = role
        subrole = text(1)
        title = text(2)
        about = [text(3), text(10), text(11)].first { !$0.isEmpty } ?? ""
        value = (values[4] as? String) ?? (values[4] as? NSNumber)?.stringValue ?? ""
        frame = CGRect(origin: AXNode.point(values[5]), size: AXNode.size(values[6]))
        isEnabled = (values[7] as? Bool) ?? true
        isFocused = (values[8] as? Bool) ?? false
        let rows = values[12] as? [AXUIElement] ?? []
        children = rows.isEmpty ? values[9] as? [AXUIElement] ?? [] : rows
    }

    var isSecure: Bool { subrole == kAXSecureTextFieldSubrole }

    var kind: String? {
        if subrole == kAXSearchFieldSubrole { return "searchfield" }
        if subrole == "AXSwitch" { return "switch" }
        if subrole == "AXTabButton" { return "tab" }
        return AXNode.kinds[role]
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    static func child(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func element(at point: CGPoint, in holder: AXUIElement) -> AXUIElement? {
        var element: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(holder, Float(point.x), Float(point.y), &element)
        return result == .success ? element : nil
    }

    private static func point(_ value: AnyObject) -> CGPoint {
        var point = CGPoint.zero
        if CFGetTypeID(value) == AXValueGetTypeID() { AXValueGetValue(value as! AXValue, .cgPoint, &point) }
        return point
    }

    private static func size(_ value: AnyObject) -> CGSize {
        var size = CGSize.zero
        if CFGetTypeID(value) == AXValueGetTypeID() { AXValueGetValue(value as! AXValue, .cgSize, &size) }
        return size
    }

    private static let kinds = [
        "AXButton": "button", "AXLink": "link", "AXTextField": "textfield", "AXTextArea": "textarea",
        "AXComboBox": "combobox", "AXPopUpButton": "popup", "AXMenuButton": "menubutton", "AXMenuItem": "menuitem",
        "AXMenuBarItem": "menu", "AXCheckBox": "checkbox", "AXRadioButton": "radio", "AXRow": "row",
        "AXCell": "cell", "AXStaticText": "text", "AXHeading": "heading", "AXImage": "image", "AXSlider": "slider",
        "AXDisclosureTriangle": "disclosure", "AXIncrementor": "stepper", "AXDockItem": "dockitem",
        "AXDateField": "textfield", "AXColorWell": "colorwell",
    ]
}
