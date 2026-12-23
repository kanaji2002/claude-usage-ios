import AppKit
import SwiftUI
import UsageCore

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    // 開発用: サンプル値で表示を画像に書き出す。 ClaudeUsage --preview out.png
    if let index = CommandLine.arguments.firstIndex(of: "--preview"),
       CommandLine.arguments.indices.contains(index + 1) {
        writePreview(to: CommandLine.arguments[index + 1])
        exit(0)
    }

    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}

@MainActor
func writePreview(to path: String) {
    let now = Date()
    let week = UsageLimit(percent: 41, resetsAt: now.addingTimeInterval(3.4 * 86400), resetText: nil)
    let stores = [
        UsageStore(snapshot: UsageSnapshot(
            session: UsageLimit(percent: 23, resetsAt: now.addingTimeInterval(8000), resetText: nil),
            week: week, fetchedAt: now)),
        UsageStore(snapshot: UsageSnapshot(session: nil, week: UsageLimit(
            percent: 93, resetsAt: now.addingTimeInterval(11.5 * 3600), resetText: nil), fetchedAt: now)),
        UsageStore(errorMessage: UsageError.cliNotFound.localizedDescription),
    ]
    let view = HStack(alignment: .top, spacing: 16) {
        ForEach(stores.indices, id: \.self) { UsageView(store: stores[$0]) }
    }.padding(20).background(Color.gray)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage,
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fputs("プレビューを作成できませんでした\n", stderr)
        exit(1)
    }
    do { try png.write(to: URL(fileURLWithPath: path)) } catch {
        fputs("\(error)\n", stderr)
        exit(1)
    }
}
