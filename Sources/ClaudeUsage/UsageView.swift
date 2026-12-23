import SwiftUI
import UsageCore

struct UsageView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        // 残り時間を毎分更新する（CLI への問い合わせは行わない）。
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 14) {
                Text("Claude 使用量").font(.system(size: 13, weight: .semibold))
                LimitRow(title: "5時間", limit: store.snapshot?.session,
                         emptyText: store.snapshot == nil ? "—" : "進行中の枠なし", now: context.date)
                LimitRow(title: "週", limit: store.snapshot?.week, emptyText: "—", now: context.date)
                footer
            }
            .padding(16)
            .frame(width: 260, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor).opacity(0.92)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.12)))
        }
    }

    private var footer: some View {
        Group {
            if let message = store.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else if let snapshot = store.snapshot {
                Text("\(snapshot.fetchedAt.formatted(date: .omitted, time: .shortened)) 更新")
                    .foregroundStyle(.secondary)
            } else {
                Text("取得中…").foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .truncationMode(.tail)
        .help(store.errorMessage ?? "10分ごとに自動更新")
    }
}

private struct LimitRow: View {
    let title: String
    let limit: UsageLimit?
    let emptyText: String
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 12))
                Spacer()
                Text(limit.map { "\(Int($0.percent.rounded()))%" } ?? "—")
                    .font(.system(size: 20, weight: .semibold).monospacedDigit())
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12))
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * min(max((limit?.percent ?? 0) / 100, 0), 1))
                }
            }
            .frame(height: 6)
            Text(caption).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch limit?.percent ?? 0 {
        case 90...: return .red
        case 70..<90: return .orange
        default: return .accentColor
        }
    }

    private var caption: String {
        guard let limit else { return emptyText }
        guard let date = limit.resetsAt else { return limit.resetText.map { "リセット: \($0)" } ?? " " }
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d H:mm"
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        guard minutes > 0 else { return "\(formatter.string(from: date)) にリセット済み" }
        let left: String
        if minutes >= 24 * 60 {
            left = "\(minutes / 1440)日\(minutes % 1440 / 60)時間"
        } else if minutes >= 60 {
            left = "\(minutes / 60)時間\(minutes % 60)分"
        } else {
            left = "\(minutes)分"
        }
        return "\(formatter.string(from: date)) にリセット（あと\(left)）"
    }
}
