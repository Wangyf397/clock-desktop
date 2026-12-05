import Cocoa

/// 覆盖整个屏幕的无边框窗口。点击或按 Esc 关闭。
final class ClockWindow: NSWindow {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onDismiss?()
            return
        }
        super.keyDown(with: event)
    }
}
