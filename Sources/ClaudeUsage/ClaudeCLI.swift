import Foundation
import UsageCore

/// 公式 CLI に `/usage` を問い合わせる。モデルは呼ばれないためトークンは消費しない。
/// 認証情報は CLI だけが扱い、このアプリは読み取らない。
enum ClaudeCLI {
    static let customPathKey = "claudePath"

    private static let arguments = [
        "-p", "/usage",
        "--output-format", "json",
        "--no-session-persistence",
        "--settings", #"{"disableAllHooks":true}"#,
        "--strict-mcp-config", "--mcp-config", #"{"mcpServers":{}}"#,
    ]

    /// 終了まで待つので、メインスレッド以外から呼ぶこと。
    static func fetch() throws -> UsageSnapshot {
        guard let path = locate() else { throw UsageError.cliNotFound }

        // プロジェクト設定の影響を受けないよう、専用の空フォルダで実行する。
        let workDir = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("ClaudeUsage/work", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        var environment = ProcessInfo.processInfo.environment
        // API キーがあるとサブスクの利用枠が返らない。
        environment.removeValue(forKey: "ANTHROPIC_API_KEY")
        // npm 版の claude は node を必要とするので、同じフォルダも PATH に含める。
        environment["PATH"] = [(path as NSString).deletingLastPathComponent,
                               "/opt/homebrew/bin", "/usr/local/bin",
                               "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")

        let output = try run(path, arguments, environment: environment, directory: workDir, timeout: 60)
        return try UsageParser.parse(output: output)
    }

    private static func locate() -> String? {
        let fm = FileManager.default
        if let custom = UserDefaults.standard.string(forKey: customPathKey), fm.isExecutableFile(atPath: custom) {
            return custom
        }
        let home = NSHomeDirectory()
        let candidates = [
            "\(home)/.local/bin/claude",
            "\(home)/.claude/local/claude",
            "\(home)/.npm-global/bin/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
        ]
        if let found = candidates.first(where: fm.isExecutableFile(atPath:)) { return found }

        // nvm などはログインシェルに聞かないと場所がわからない。
        let output = try? run("/bin/zsh", ["-lic", "whence -p claude"],
                              environment: ProcessInfo.processInfo.environment,
                              directory: fm.homeDirectoryForCurrentUser, timeout: 15)
        return output?.split(whereSeparator: \.isNewline).map(String.init)
            .last { $0.hasPrefix("/") && fm.isExecutableFile(atPath: $0) }
    }

    private static func run(_ path: String, _ arguments: [String], environment: [String: String],
                            directory: URL, timeout: TimeInterval) throws -> String {
        // パイプの詰まりや孫プロセスによる待ち続けを避けるため、出力は一時ファイルで受ける。
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-usage-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil,
                                       attributes: [.posixPermissions: 0o600])
        defer { try? FileManager.default.removeItem(at: outputURL) }
        let handle = try FileHandle(forWritingTo: outputURL)
        defer { try? handle.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = handle

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + 3) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
            throw UsageError.timedOut
        }
        return String(decoding: try Data(contentsOf: outputURL), as: UTF8.self)
    }
}
