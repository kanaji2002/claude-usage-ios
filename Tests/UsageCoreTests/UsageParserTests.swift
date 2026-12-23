import XCTest
@testable import UsageCore

final class UsageParserTests: XCTestCase {
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testJSONWithBothLimits() throws {
        let output = #"{"is_error":false,"result":"You are currently using your subscription to power your Claude Code usage\n\nCurrent session: 18% used · resets Nov 1, 3:29am (Europe/Berlin)\nCurrent week (all models): 19% used · resets Nov 4 at 1am (Asia/Taipei)\nCurrent week (Fable): 77% used · resets Nov 4 at 1am (Asia/Taipei)"}"#
        let s = try UsageParser.parse(output: "warning: something\n" + output, now: date("2026-10-31T23:25:00Z"))
        XCTAssertEqual(s.session?.percent, 18)
        XCTAssertEqual(s.session?.resetsAt, date("2026-11-01T02:29:00Z"))
        XCTAssertEqual(s.week?.percent, 19)
        XCTAssertEqual(s.week?.resetsAt, date("2026-11-03T17:00:00Z"))
    }

    func testExtraClauseBeforeReset() throws {
        let text = "Current session: 5% used · 27m of 5h · resets Dec 18, 2pm (UTC)\nCurrent week (all models): 4% used · day 4 of 7 · resets Dec 22, 9am (UTC)"
        let s = try UsageParser.parse(output: text, now: date("2026-12-18T09:27:00Z"))
        XCTAssertEqual(s.session?.percent, 5)
        XCTAssertEqual(s.session?.resetsAt, date("2026-12-18T14:00:00Z"))
        XCTAssertEqual(s.week?.resetsAt, date("2026-12-22T09:00:00Z"))
    }

    func testMissingSessionLine() throws {
        let s = try UsageParser.parse(output: "Current week (all models): 7% used · resets Nov 6, 11:59pm (UTC)",
                                      now: date("2026-11-01T00:00:00Z"))
        XCTAssertNil(s.session)
        XCTAssertEqual(s.week?.percent, 7)
    }

    func testYearRollover() {
        XCTAssertEqual(UsageParser.resetDate(from: "Jan 2, 9am (UTC)", now: date("2026-12-30T00:00:00Z")),
                       date("2027-01-02T09:00:00Z"))
    }

    func testTimeOnlyAndMidnight() {
        let now = date("2026-12-23T20:00:00Z")
        XCTAssertEqual(UsageParser.resetDate(from: "5:59pm (UTC)", now: now), date("2026-12-24T17:59:00Z"))
        XCTAssertEqual(UsageParser.resetDate(from: "Dec 24 at 12am (UTC)", now: now), date("2026-12-24T00:00:00Z"))
    }

    func testUnknownResetKeepsText() throws {
        let s = try UsageParser.parse(output: "Current session: 5% used · resets soon")
        XCTAssertNil(s.session?.resetsAt)
        XCTAssertEqual(s.session?.resetText, "soon")
    }

    func testAPIKeyOutputIsNotSubscription() {
        XCTAssertThrowsError(try UsageParser.parse(output: #"{"result":"Estimated cost:        $0.0000\nUsage: 0 input"}"#)) {
            XCTAssertEqual($0 as? UsageError, .notSubscription)
        }
    }

    func testErrorTextIsSurfaced() {
        XCTAssertThrowsError(try UsageParser.parse(output: #"{"result":"Failed to load usage data"}"#)) {
            XCTAssertEqual($0 as? UsageError, .unreadable("Failed to load usage data"))
        }
    }
}
