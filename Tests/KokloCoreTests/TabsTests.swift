import Foundation
import Testing

@testable import KokloCore

private func strip(_ count: Int, active: Int) -> (TabStrip, [BrowserTab]) {
    let tabs = (0..<count).map { BrowserTab(title: "aba \($0)", url: URL(string: "https://example.org/\($0)")) }
    return (TabStrip(tabs, active: tabs[active].id), tabs)
}

@Test func aNewTabGoesToTheEndAndBecomesActive() {
    var (tabs, old) = strip(3, active: 0)
    tabs.open()
    #expect(tabs.tabs.count == 4)
    #expect(tabs.tabs.prefix(3).map(\.id) == old.map(\.id))
    #expect(tabs.active.isNew)
    #expect(tabs.active.title == "Nova aba")
}

@Test func closingTheActiveTabActivatesTheRightNeighbour() {
    var (tabs, old) = strip(3, active: 1)
    let kept = tabs.close(old[1].id)
    #expect(kept)
    #expect(tabs.activeID == old[2].id)
}

@Test func closingTheLastActiveTabActivatesTheLeftNeighbour() {
    var (tabs, old) = strip(3, active: 2)
    let kept = tabs.close(old[2].id)
    #expect(kept)
    #expect(tabs.activeID == old[1].id)
}

@Test func closingAnotherTabKeepsTheActiveOne() {
    var (tabs, old) = strip(3, active: 2)
    let kept = tabs.close(old[0].id)
    #expect(kept)
    #expect(tabs.activeID == old[2].id)
    #expect(tabs.tabs.count == 2)
}

@Test func closingTheOnlyTabLeavesABlankOneAndSaysSo() {
    var (tabs, old) = strip(1, active: 0)
    let kept = tabs.close(old[0].id)
    #expect(!kept)
    #expect(tabs.tabs.count == 1)
    #expect(tabs.active.isNew)
}

@Test func selectingAnUnknownTabChangesNothing() {
    var (tabs, old) = strip(2, active: 1)
    tabs.select(UUID())
    #expect(tabs.activeID == old[1].id)
}

@Test func anEmptyStripStartsWithABlankTab() {
    #expect(TabStrip([]).active.isNew)
}

@Test(arguments: [(1, 236.0), (4, 184.0), (6, 121.0), (20, 120.0)])
func tabsShrinkFromTheWidestToTheNarrowest(count: Int, width: Double) {
    #expect(TabLayout.width(count: count, available: 746, gap: 3, widest: 236, narrowest: 120) == width)
}

@Test func theStripScrollsOnlyWhenTheNarrowestTabsDoNotFit() {
    #expect(!TabLayout.overflows(count: 6, available: 746, gap: 3, narrowest: 120))
    #expect(TabLayout.overflows(count: 7, available: 746, gap: 3, narrowest: 120))
}
