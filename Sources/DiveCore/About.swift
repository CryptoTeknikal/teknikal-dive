public enum About {
    public static func text(hotkeys: UserHotkeys) -> String {
        var parts: [String] = []
        if !hotkeys.all.isEmpty {
            parts.append(
                """
                The user's own hotkeys on this Mac, and what each does. To use one, send the step hotkey with its keys \
                as text; the key step cannot press them. When one does what the user wants, prefer it over clicking \
                there. The user may also name one by its keys ("caps lock F").
                <hotkeys>
                \(hotkeys.text)
                </hotkeys>
                """)
        }
        return parts.map { "\n\n" + $0 }.joined()
    }
}
