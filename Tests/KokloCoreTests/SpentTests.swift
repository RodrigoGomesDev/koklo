import Foundation
import Testing

@testable import KokloCore

struct SpentTests {
    @Test func addsUpBySiteAndDay() throws {
        let store = try Store(path: ":memory:")
        let calendar = Calendar.current
        let now = calendar.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        for (address, seconds, back) in [("a.org/um", 60.0, 0), ("a.org/dois", 30, 0), ("b.org", 200, 1), ("c.org", 9, 9)] {
            let id = try store.addVisit(
                tab: UUID(), url: URL(string: "https://\(address)")!, title: "", parent: nil,
                now: now.addingTimeInterval(Double(-back) * 86_400))
            try store.addVisitSeconds(id, seconds)
        }
        let week = store.spent(days: 7, now: now)
        #expect(week.sites.map(\.site) == ["b.org", "a.org"])
        #expect(week.days.count == 7 && week.days.last?.seconds == 90)
        #expect(store.spent(days: 1, now: now).total == 90)
    }

    @Test func writesDurations() {
        #expect(Spent.text(42) == "42 s")
        #expect(Spent.text(750) == "12 min")
        #expect(Spent.text(3600) == "1 h")
        #expect(Spent.text(4800) == "1 h 20 min")
    }

    @Test func keepsWhatWasRubbedOut() throws {
        let store = try Store(path: ":memory:")
        try store.setErased(["#faixa", "body > div:nth-of-type(2)"], on: "a.org")
        #expect(store.erased(on: "a.org") == ["#faixa", "body > div:nth-of-type(2)"])
        #expect(store.erased(on: "b.org").isEmpty)
    }
}
