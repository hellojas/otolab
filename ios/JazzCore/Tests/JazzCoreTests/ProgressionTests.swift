import XCTest
@testable import JazzCore

final class ProgressionTests: XCTestCase {
    var rules = ProgressionRules()

    func testNoOfferUntilTwiceClean() {
        var item = ItemProgress(tempo: 80)
        XCTAssertNil(ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 0, redDay: false))
        let offer = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 0, redDay: false)
        XCTAssertEqual(offer?.lever, .key)
        XCTAssertEqual(offer?.from, "C"); XCTAssertEqual(offer?.to, "F")
        XCTAssertEqual(offer?.trigger, .twiceInARow)
    }
    func testFailResetsStreak() {
        var item = ItemProgress(tempo: 80)
        _ = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 0, redDay: false)
        _ = ProgressionEngine.afterTake(clean: false, item: &item, rules: rules, keysDoneToday: 0, redDay: false)
        XCTAssertEqual(item.cleanStreak, 0)
    }
    func testOneNewKeyPerDayFallsBackToTempo() {
        var item = ItemProgress(tempo: 80)
        _ = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 1, redDay: false)
        let offer = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 1, redDay: false)
        XCTAssertEqual(offer?.lever, .tempo)
        XCTAssertEqual(offer?.to, "84 BPM")
    }
    func testRedDayNeverRaisesTempo() {
        var item = ItemProgress(tempo: 80)
        _ = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 1, redDay: true)
        let offer = ProgressionEngine.afterTake(clean: true, item: &item, rules: rules, keysDoneToday: 1, redDay: true)
        XCTAssertEqual(offer?.lever, .hold)
    }
    func testApplyChangesExactlyOneLever() {
        var item = ItemProgress(tempo: 80)
        let o = ProgressionOffer(lever: .tempo, from: "80", to: "84", trigger: .cleanAtTempo, why: "")
        ProgressionEngine.apply(o, to: &item, rules: rules)
        XCTAssertEqual(item.tempo, 84); XCTAssertEqual(item.keyIndex, 0)
    }
    func testThreeKeysUnlocksNextConcept() {
        var item = ItemProgress(tempo: 80)
        item.cleanKeys = [0, 5, 10]
        XCTAssertTrue(ProgressionEngine.unlocksNextConcept(item, rules: rules))
    }
    func testKeyMatrix() {
        var m = KeyMatrix()
        m.record(key: 0, tempo: 80, clean: true)
        m.record(key: 0, tempo: 88, clean: true)
        m.record(key: 5, tempo: 80, clean: false)
        XCTAssertEqual(m.cleanCount, 1); XCTAssertEqual(m.cleanTempo[0], 88)
        XCTAssertEqual(m.nextKey(order: .cycleOfFourths), 5)
    }
}
