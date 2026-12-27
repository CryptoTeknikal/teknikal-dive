import DiveCore
import Foundation

enum HotkeyFile {
    static func read() -> UserHotkeys {
        let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(UserHotkeys.karabiner)
        return (try? Data(contentsOf: file)).map(UserHotkeys.init(karabiner:)) ?? .none
    }
}
