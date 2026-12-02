import XCTest
@testable import JazzCore

final class AssessmentReviewTests: XCTestCase {
    func testSingBackThreeOfFour() {
        XCTAssertTrue(Assessment.singBackPassed(sung: [60, 62, 64, 67]))
        XCTAssertTrue(Assessment.singBackPassed(sung: [72, 63, 64, 67]))   // octave + one semitone off
        XCTAssertFalse(Assessment.singBackPassed(sung: [60, 65, 69, 70]))
    }
    func testStartingKeyIsFurthestClean() {
        var a = AssessmentResult(); a.guideToneCleanKeys = [0, 5, 10]
        XCTAssertEqual(a.startingKey, 10); XCTAssertEqual(a.startingKeyIndex, 2); XCTAssertEqual(a.level, .beginner)
        a.guideToneCleanKeys = Array(cycleOfFourths.prefix(5)); XCTAssertEqual(a.level, .intermediate)
    }
    func testSingBackFailStartsWithEar() {
        var a = AssessmentResult(); a.singBackPassed = false
        XCTAssertTrue(a.startsWithEarOnly)
        let p = Assessment.plannerInput(a, goal: .bebop, instrument: .altoSax)
        XCTAssertEqual(p.currentConcept, .guideTones)
        XCTAssertTrue(p.earDrill.contains("start here"))
    }
    func testTempoFloor() { XCTAssertEqual(AssessmentResult().startingTempo, 80) }
    func testInstrumentTransposition() {
        XCTAssertEqual(Instrument.altoSax.transposition, .eFlat)
        XCTAssertEqual(Instrument.tenorSax.transposition, .bFlat)
        XCTAssertTrue(Instrument.piano.micIsHard)
        XCTAssertEqual(Instrument.piano.inputKind, .pianoOneHand)
    }
    func testSpacedReviewLadder() {
        let s = ReviewSchedule.practitioner
        XCTAssertEqual(s.intervalsDays, [1, 3, 7, 14, 30])
        let cal = Calendar(identifier: .gregorian)
        let d0 = Date(timeIntervalSince1970: 0)
        let dates = s.dates(from: d0, calendar: cal)
        XCTAssertEqual(cal.dateComponents([.day], from: d0, to: dates[0]).day, 1)
        XCTAssertEqual(cal.dateComponents([.day], from: d0, to: dates[2]).day, 11)
        let pass = s.nextDue(afterPassing: 0, on: d0, calendar: cal)
        XCTAssertEqual(pass.step, 1); XCTAssertEqual(cal.dateComponents([.day], from: d0, to: pass.due).day, 3)
        let fail = s.nextDue(afterFailing: 2, on: d0, calendar: cal)
        XCTAssertEqual(fail.step, 1)   // one step back, never reset to zero
        XCTAssertEqual(cal.dateComponents([.day], from: d0, to: fail.due).day, 1)
        let st = ReviewItemState(step: 1, due: pass.due)
        XCTAssertEqual(st.status(on: pass.due, calendar: cal), .due)
        XCTAssertEqual(st.status(on: d0, calendar: cal), .scheduled)
        XCTAssertEqual(st.status(on: d0.addingTimeInterval(86400 * 10), calendar: cal), .overdue)
    }
    func testReviewNeverExceedsSixtyDays() {
        let s = ReviewSchedule(intervalsDays: [1, 3, 7, 14, 30, 90])
        let cal = Calendar(identifier: .gregorian)
        let d0 = Date(timeIntervalSince1970: 0)
        let r = s.nextDue(afterPassing: 4, on: d0, calendar: cal)
        XCTAssertEqual(cal.dateComponents([.day], from: d0, to: r.due).day, 60)
    }
}
