import Foundation
import Testing

@testable import KokloCore

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func at(_ hour: Int, _ minute: Int) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: hour, minute: minute))!
}

@Test func theCurrentStepSaysYouAreHere() {
    let step = PathStep(source: .page(site: "pt.wikipedia.org"), title: "Serra", visitedAt: at(21, 50))
    #expect(PathText.detail(step, isCurrent: true, calendar: utc) == "você está aqui")
}

@Test func aSearchShowsWhereAndWhen() {
    let step = PathStep(source: .search(engine: "searchbr"), title: "travessia", visitedAt: at(21, 40))
    #expect(PathText.detail(step, isCurrent: false, calendar: utc) == "busca no searchbr, 21:40")
}

@Test(arguments: [(0.0, "mochileiros.com"), (20.0, "mochileiros.com, 1 min"), (360.0, "mochileiros.com, 6 min")])
func aPageShowsTheSiteAndTheTimeRead(seconds: Double, text: String) {
    let step = PathStep(
        source: .page(site: "mochileiros.com"), title: "Travessia", visitedAt: at(21, 42), readingSeconds: seconds)
    #expect(PathText.detail(step, isCurrent: false, calendar: utc) == text)
}

@Test func anEarlierTrailShowsItsPagesAndStart() {
    let trail = Trail(title: "Polvilho", letter: "p", pages: 4, startedAt: at(18, 12))
    #expect(PathText.detail(trail, calendar: utc) == "4 páginas, 18:12")
    #expect(PathText.pages(1) == "1 página")
}
