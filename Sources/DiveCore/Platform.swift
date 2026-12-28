public struct Platform: Sendable {
    public let name: String
    public let server: String
    public let shortcutKey: KeyCombo.Modifier
    public let browsers: Set<String>
    let messengers: Set<String>
    let risky: Set<String>
    let linkSchemes: Set<String>
    let shortcutExamples: String
    let hint: String
    let hasHotkeys: Bool
    let keyAliases: [String: String]
    let keyNames: [String: String]
    let modifierNames: [KeyCombo.Modifier: String]
    let keySeparator: String
    let sends: @Sendable (KeyCombo, Front) -> Bool
    let deletes: @Sendable (KeyCombo, Front) -> Bool

    #if os(Windows)
        public static let current = windows
    #else
        public static let current = mac
    #endif
}

extension Platform {
    public static let mac = Platform(
        name: "Mac", server: "mac", shortcutKey: .command,
        browsers: [
            "com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "company.thebrowser.Browser",
            "company.thebrowser.dia", "org.mozilla.firefox", "com.brave.Browser", "com.vivaldi.Vivaldi",
            "com.operasoftware.Opera", "app.zen-browser.zen", "com.openai.atlas",
        ],
        messengers: [
            "net.whatsapp.WhatsApp", "desktop.WhatsApp", "ru.keepcoder.Telegram", "org.telegram.desktop",
            "com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.teams2",
            "com.apple.mail", "com.microsoft.Outlook", "jp.naver.line.mac", "org.whispersystems.signal-desktop",
            "com.facebook.archon", "us.zoom.xos",
        ],
        risky: [], linkSchemes: ["http", "https", "mailto", "x-apple.systempreferences"],
        shortcutExamples: "cmd+n, return, escape", hint: "", hasHotkeys: true,
        keyAliases: ["delete": "backspace", "del": "backspace"], keyNames: ["backspace": "Delete"],
        modifierNames: [.control: "⌃", .option: "⌥", .shift: "⇧", .command: "⌘"], keySeparator: "",
        sends: { combo, _ in combo.key == .returnKey && combo.modifiers.contains(.command) },
        deletes: { combo, front in
            guard combo.key == .backspace, combo.modifiers.contains(.command) else { return false }
            return front.bundleID == "com.apple.finder" || combo.modifiers.contains(.shift)
        })

    public static let windows = Platform(
        name: "Windows PC", server: "pc", shortcutKey: .control,
        browsers: [
            "msedge.exe", "chrome.exe", "firefox.exe", "brave.exe", "vivaldi.exe", "opera.exe", "arc.exe", "dia.exe",
            "zen.exe", "comet.exe", "chromium.exe",
        ],
        messengers: windowsMessengers,
        risky: ["empty", "kosongkan"], linkSchemes: ["http", "https", "mailto", "ms-settings"],
        shortcutExamples: "ctrl+n, win+e, enter, escape",
        hint: """

            - This is Windows: shortcuts use ctrl, not cmd. Settings pages open with open_url, like ms-settings:sound.
            """,
        hasHotkeys: false, keyAliases: ["delete": "forwarddelete", "del": "forwarddelete"],
        keyNames: ["forwarddelete": "Delete", "return": "Enter"],
        modifierNames: [.control: "Ctrl", .option: "Alt", .shift: "Shift", .command: "Win"], keySeparator: " + ",
        sends: { combo, front in
            if combo.key == .returnKey { return combo.modifiers.contains(.control) }
            return combo.text == "option+s" && ["olk.exe", "outlook.exe"].contains(front.bundleID)
        },
        deletes: { combo, front in
            if front.focused?.isWriting == true { return false }
            let isFiles = front.bundleID == "explorer.exe"
            if isFiles, combo.text == "control+d" { return true }
            guard combo.key == .forwardDelete else { return false }
            return isFiles || combo.modifiers.contains(.shift) || windowsMessengers.contains(front.bundleID)
        })

    private static let windowsMessengers: Set<String> = [
        "whatsapp.exe", "whatsapp.root.exe", "telegram.exe", "slack.exe", "discord.exe", "ms-teams.exe", "teams.exe",
        "olk.exe", "outlook.exe", "hxoutlook.exe", "thunderbird.exe", "line.exe", "signal.exe", "messenger.exe",
        "zoom.exe", "weixin.exe", "wechat.exe", "phoneexperiencehost.exe",
    ]
}
