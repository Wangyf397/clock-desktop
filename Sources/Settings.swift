import Foundation

/// 用户偏好，存在 UserDefaults 里。
final class Settings {
    static let shared = Settings()

    private let defaults = UserDefaults.standard

    private enum Key {
        static let alwaysOn = "alwaysOn"
        static let idleMinutes = "idleMinutes"
        static let screenID = "screenID"
        static let drift = "drift"
        static let hideCursor = "hideCursor"
        static let preventSleep = "preventSleep"
        static let use24Hour = "use24Hour"
        static let showSeconds = "showSeconds"
        static let fontStyle = "fontStyle"
        static let theme = "theme"
    }

    /// 启动后是否直接常驻显示。用户点击时钟关闭后会置回 false。
    var alwaysOn: Bool {
        get { defaults.object(forKey: Key.alwaysOn) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.alwaysOn) }
    }

    /// 0 表示关闭空闲触发；否则为无操作多少分钟后出现。
    var idleMinutes: Int {
        get { defaults.integer(forKey: Key.idleMinutes) }
        set { defaults.set(newValue, forKey: Key.idleMinutes) }
    }

    /// nil 表示自动选择副屏。
    var screenID: String? {
        get { defaults.string(forKey: Key.screenID) }
        set { defaults.set(newValue, forKey: Key.screenID) }
    }

    /// 防烧屏漂移，默认关闭（LCD 不需要）。
    var drift: Bool {
        get { defaults.bool(forKey: Key.drift) }
        set { defaults.set(newValue, forKey: Key.drift) }
    }

    /// 鼠标静止后自动隐藏指针。
    var hideCursor: Bool {
        get { defaults.object(forKey: Key.hideCursor) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.hideCursor) }
    }

    /// 显示时钟期间阻止显示器休眠。
    var preventSleep: Bool {
        get { defaults.bool(forKey: Key.preventSleep) }
        set { defaults.set(newValue, forKey: Key.preventSleep) }
    }

    /// 24 小时制（默认开）。
    var use24Hour: Bool {
        get { defaults.object(forKey: Key.use24Hour) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.use24Hour) }
    }

    /// 是否显示秒。
    var showSeconds: Bool {
        get { defaults.bool(forKey: Key.showSeconds) }
        set { defaults.set(newValue, forKey: Key.showSeconds) }
    }

    /// 字体（ClockFontStyle 的 rawValue）。
    var fontStyle: String {
        get { defaults.string(forKey: Key.fontStyle) ?? "system" }
        set { defaults.set(newValue, forKey: Key.fontStyle) }
    }

    /// 主题（ClockTheme 的 rawValue）。
    var theme: String {
        get { defaults.string(forKey: Key.theme) ?? "classic" }
        set { defaults.set(newValue, forKey: Key.theme) }
    }
}
