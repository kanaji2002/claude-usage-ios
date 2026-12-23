import AppKit
import SwiftUI

/// デスクトップ上に置く枠なしパネル。ドラッグで移動でき、位置は記憶される。
final class DesktopPanel: NSPanel {
    private static let frameName = "ClaudeUsagePanel"

    init(rootView: UsageView, menu: NSMenu) {
        let host = DraggableHostingView(rootView: rootView)
        host.menu = menu
        super.init(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = host
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        if !setFrameUsingName(Self.frameName) || !isOnAnyScreen { moveToTopRight() }
        setFrameAutosaveName(Self.frameName)
    }

    func setAlwaysOnTop(_ onTop: Bool) {
        // 通常はデスクトップアイコンのすぐ上、つまり他のウインドウの後ろに置く。
        level = onTop ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        orderFrontRegardless()
    }

    /// 外部ディスプレイを外したときなどに、画面外へ取り残されないようにする。
    func ensureVisible() {
        if !isOnAnyScreen { moveToTopRight() }
    }

    private var isOnAnyScreen: Bool {
        NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
    }

    private func moveToTopRight() {
        guard let area = NSScreen.main?.visibleFrame else { return }
        setFrameTopLeftPoint(NSPoint(x: area.maxX - frame.width - 20, y: area.maxY - 20))
    }
}

private final class DraggableHostingView: NSHostingView<UsageView> {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) {
        guard let menu else { return super.rightMouseDown(with: event) }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}
