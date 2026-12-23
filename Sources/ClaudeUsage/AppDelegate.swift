import AppKit
import Combine
import ServiceManagement
import UsageCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let onTopKey = "alwaysOnTop"

    private let store = UsageStore()
    private let menu = NSMenu()
    private var statusItem: NSStatusItem?
    private var panel: DesktopPanel?
    private var cancellables: Set<AnyCancellable> = []

    private lazy var onTopItem: NSMenuItem = self.item("常に手前に表示", #selector(toggleOnTop))
    private lazy var loginItem: NSMenuItem = self.item("ログイン時に起動", #selector(toggleLogin))

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        menu.items = [
            item("今すぐ更新", #selector(refresh)),
            .separator(),
            onTopItem,
            loginItem,
            item("claude の場所を選択…", #selector(chooseCLI)),
            .separator(),
            item("終了", #selector(quit)),
        ]

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "gauge.medium", accessibilityDescription: "Claude 使用量")
        statusItem.button?.imagePosition = .imageLeading
        statusItem.menu = menu
        self.statusItem = statusItem

        store.$snapshot.sink { [weak self] snapshot in
            guard let snapshot else { return }
            let values = [snapshot.session, snapshot.week].map { limit in
                limit.map { "\(Int($0.percent.rounded()))%" } ?? "—"
            }
            self?.statusItem?.button?.title = " " + values.joined(separator: " / ")
            self?.statusItem?.button?.toolTip = "5時間 / 週"
        }.store(in: &cancellables)

        let panel = DesktopPanel(rootView: UsageView(store: store), menu: menu)
        panel.setAlwaysOnTop(UserDefaults.standard.bool(forKey: Self.onTopKey))
        self.panel = panel
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        store.start()
    }

    func menuWillOpen(_ menu: NSMenu) {
        onTopItem.state = UserDefaults.standard.bool(forKey: Self.onTopKey) ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func refresh() { store.refresh() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func screensChanged() { panel?.ensureVisible() }

    @objc private func toggleOnTop() {
        let next = !UserDefaults.standard.bool(forKey: Self.onTopKey)
        UserDefaults.standard.set(next, forKey: Self.onTopKey)
        panel?.setAlwaysOnTop(next)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }

    @objc private func chooseCLI() {
        NSApp.activate(ignoringOtherApps: true)
        let dialog = NSOpenPanel()
        dialog.message = "claude の実行ファイルを選択（ターミナルの `which claude` で確認できます）"
        dialog.showsHiddenFiles = true
        dialog.resolvesAliases = false
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        UserDefaults.standard.set(url.path, forKey: ClaudeCLI.customPathKey)
        store.refresh()
    }
}
