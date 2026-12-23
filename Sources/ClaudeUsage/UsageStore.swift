import AppKit
import Combine
import UsageCore

@MainActor
final class UsageStore: ObservableObject {
    static let interval: TimeInterval = 10 * 60

    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRefreshing = false

    private var timer: Timer?
    private var activity: NSObjectProtocol?

    init(snapshot: UsageSnapshot? = nil, errorMessage: String? = nil) {
        self.snapshot = snapshot
        self.errorMessage = errorMessage
    }

    func start() {
        // App Nap で10分間隔が延びるのを防ぐ（Mac のスリープは妨げない）。
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "10分ごとの使用量更新")

        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                // 復帰直後はネットワークが未接続のことが多い。
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                self?.refresh()
            }
        }
        refresh()
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try ClaudeCLI.fetch() }
            Task { @MainActor in
                self.isRefreshing = false
                switch result {
                case .success(let snapshot):
                    self.snapshot = snapshot
                    self.errorMessage = nil
                case .failure(let error):
                    // 前回の値は残し、更新できていないことだけを伝える。
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}
