import Foundation

/// 1つの利用枠（5時間セッション / 週）の使用状況。
public struct UsageLimit: Equatable {
    public let percent: Double
    public let resetsAt: Date?
    /// 日時として解釈できなかったときに、そのまま表示するための原文。
    public let resetText: String?

    public init(percent: Double, resetsAt: Date?, resetText: String?) {
        self.percent = percent
        self.resetsAt = resetsAt
        self.resetText = resetText
    }
}

public struct UsageSnapshot: Equatable {
    /// 進行中の5時間枠がないとき、CLI はこの行を出力しないため nil になる。
    public let session: UsageLimit?
    public let week: UsageLimit?
    public let fetchedAt: Date

    public init(session: UsageLimit?, week: UsageLimit?, fetchedAt: Date) {
        self.session = session
        self.week = week
        self.fetchedAt = fetchedAt
    }
}

public enum UsageError: LocalizedError, Equatable {
    case cliNotFound
    case timedOut
    case notSubscription
    case unreadable(String)

    public var errorDescription: String? {
        switch self {
        case .cliNotFound: return "claude コマンドが見つかりません"
        case .timedOut: return "claude の応答がありません"
        case .notSubscription: return "サブスクでのログインが必要です"
        case .unreadable(let text): return text.isEmpty ? "使用量を読み取れません" : text
        }
    }
}

public enum UsageParser {
    /// `claude -p /usage --output-format json` の出力を解釈する。
    public static func parse(output: String, now: Date = Date()) throws -> UsageSnapshot {
        let text = resultText(from: output)
        var session: UsageLimit?
        var week: UsageLimit?

        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if session == nil, let rest = suffix(of: line, after: "Current session:") {
                session = limit(from: rest, now: now)
            } else if week == nil, let rest = suffix(of: line, after: "Current week (all models):") {
                week = limit(from: rest, now: now)
            }
        }

        guard session != nil || week != nil else {
            // API キー利用時・未ログイン時は、利用枠の代わりに費用の集計が返る。
            if text.contains("Estimated cost:") || text.contains("Total cost:") {
                throw UsageError.notSubscription
            }
            let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            throw UsageError.unreadable(String(firstLine.prefix(80)))
        }
        return UsageSnapshot(session: session, week: week, fetchedAt: now)
    }

    private struct CLIResult: Decodable { let result: String }

    private static func resultText(from output: String) -> String {
        // JSON の前後に警告が混ざることがあるので、行ごとに探す。
        for line in output.split(whereSeparator: \.isNewline) where line.hasPrefix("{") {
            if let decoded = try? JSONDecoder().decode(CLIResult.self, from: Data(line.utf8)) {
                return decoded.result
            }
        }
        return output
    }

    private static func suffix(of line: String, after label: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix(label) else { return nil }
        return String(trimmed.dropFirst(label.count))
    }

    private static func limit(from text: String, now: Date) -> UsageLimit? {
        guard let match = groups(#"(\d+(?:\.\d+)?)\s*% used"#, in: text),
              let raw = match[1], let percent = Double(raw) else { return nil }
        let reset = groups(#"resets\s+(.+)$"#, in: text)?[1]
        return UsageLimit(percent: percent,
                          resetsAt: reset.flatMap { resetDate(from: $0, now: now) },
                          resetText: reset)
    }

    /// 例: "Nov 1, 3:29am (Europe/Berlin)" / "Nov 2 at 12am (Asia/Taipei)" / "5:59pm (UTC)"
    static func resetDate(from text: String, now: Date) -> Date? {
        let pattern = #"^(?:([A-Za-z]{3})[a-z]*\s+(\d{1,2})(?:,|\s+at)?\s+)?(\d{1,2})(?::(\d{2}))?\s*([ap]m)\s*(?:\(([^)]+)\))?"#
        guard let g = groups(pattern, in: text),
              let hourText = g[3], let hour12 = Int(hourText), (1...12).contains(hour12),
              let ampm = g[5]?.lowercased() else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        if let zoneName = g[6] {
            guard let zone = TimeZone(identifier: zoneName) else { return nil }
            calendar.timeZone = zone
        }
        var parts = DateComponents()
        parts.hour = hour12 % 12 + (ampm == "pm" ? 12 : 0)
        parts.minute = g[4].flatMap(Int.init) ?? 0

        guard let monthText = g[1], let dayText = g[2] else {
            // 時刻だけのときは、次にその時刻になる日時とみなす。
            return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime)
        }
        let months = ["jan", "feb", "mar", "apr", "may", "jun",
                      "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let month = months.firstIndex(of: monthText.lowercased()) else { return nil }
        parts.month = month + 1
        parts.day = Int(dayText)

        // 年は出力に含まれないため、現在に最も近い年を選ぶ（年末年始対策）。
        let year = calendar.component(.year, from: now)
        return (year - 1...year + 1).compactMap { candidate -> Date? in
            var p = parts
            p.year = candidate
            return calendar.date(from: p)
        }.min { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }
    }

    private static func groups(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }
}
