import Foundation
import Testing

@testable import KokloCore

struct WeightTests {
    private let old = Weight.Idle(id: UUID(), bytes: 300, seen: Date(timeIntervalSince1970: 1))
    private let new = Weight.Idle(id: UUID(), bytes: 500, seen: Date(timeIntervalSince1970: 2))

    @Test func putsAwayTheLongestLeftAloneUntilItFits() {
        #expect(Weight.toSleep([new, old], total: 1000, limit: 800) == [old.id])
        #expect(Weight.toSleep([new, old], total: 1000, limit: 100) == [old.id, new.id])
    }

    @Test func leavesEverythingWhenItFitsOrThereIsNoLimit() {
        #expect(Weight.toSleep([old], total: 700, limit: 800).isEmpty)
        #expect(Weight.toSleep([old], total: 700, limit: 0).isEmpty)
    }

    @Test func writesSizes() {
        #expect(Weight.text(190 * 1_048_576) == "190 MB")
        #expect(Weight.text(Weight.gigabyte * 2) == "2 GB")
        #expect(Weight.text(Weight.gigabyte + Weight.gigabyte / 5) == "1,2 GB")
        #expect(Weight.text(1010 * 1_048_576) == "1 GB")
    }
}
