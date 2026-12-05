import AppKit

/// 配色主题。
enum ClockTheme: String, CaseIterable {
    case classic
    case midnight
    case warm

    var displayName: String {
        switch self {
        case .classic: return "经典黑"
        case .midnight: return "午夜蓝"
        case .warm: return "暖夜"
        }
    }

    var background: NSColor {
        switch self {
        case .classic:
            return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        case .midnight:
            return NSColor(srgbRed: 0.012, green: 0.016, blue: 0.035, alpha: 1)
        case .warm:
            return NSColor(srgbRed: 0.043, green: 0.035, blue: 0.028, alpha: 1)
        }
    }

    var card: NSColor {
        switch self {
        case .classic:
            return NSColor(srgbRed: 0.098, green: 0.098, blue: 0.104, alpha: 1)
        case .midnight:
            return NSColor(srgbRed: 0.055, green: 0.085, blue: 0.155, alpha: 1)
        case .warm:
            return NSColor(srgbRed: 0.115, green: 0.095, blue: 0.078, alpha: 1)
        }
    }

    var digit: NSColor {
        switch self {
        case .classic:
            return NSColor(srgbRed: 0.972, green: 0.972, blue: 0.962, alpha: 1)
        case .midnight:
            return NSColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 1)
        case .warm:
            return NSColor(srgbRed: 0.96, green: 0.91, blue: 0.84, alpha: 1)
        }
    }

    var date: NSColor {
        switch self {
        case .classic:
            return NSColor(srgbRed: 0.50, green: 0.50, blue: 0.52, alpha: 1)
        case .midnight:
            return NSColor(srgbRed: 0.45, green: 0.53, blue: 0.66, alpha: 1)
        case .warm:
            return NSColor(srgbRed: 0.60, green: 0.54, blue: 0.46, alpha: 1)
        }
    }
}

/// 数字字体。
enum ClockFontStyle: String, CaseIterable {
    case system
    case rounded
    case mono
    case serif

    var displayName: String {
        switch self {
        case .system: return "系统黑体"
        case .rounded: return "圆体"
        case .mono: return "等宽"
        case .serif: return "衬线"
        }
    }

    func font(size: CGFloat) -> NSFont {
        switch self {
        case .system:
            return NSFont.systemFont(ofSize: size, weight: .bold)
        case .mono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: .bold)
        case .rounded, .serif:
            let base = NSFont.systemFont(ofSize: size, weight: .bold)
            let design: NSFontDescriptor.SystemDesign = (self == .rounded) ? .rounded : .serif
            if let descriptor = base.fontDescriptor.withDesign(design),
               let font = NSFont(descriptor: descriptor, size: size) {
                return font
            }
            return base
        }
    }
}
