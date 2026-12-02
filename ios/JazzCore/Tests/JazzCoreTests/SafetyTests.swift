import XCTest
@testable import JazzCore

/// Safety gates are a launch blocker: these tests assert they are logic, not copy.
final class SafetyTests: XCTestCase {
    func testAllClearIsFull() {
        let r = SafetyGate.route(CheckIn())
        XCTAssertEqual(r.level, .full); XCTAssertFalse(r.isRed); XCTAssertFalse(r.noTempoIncrease)
    }
    func testHandPainStopsPlaying() {
        let r = SafetyGate.route(CheckIn(hands: .pain, voice: .fine, earsSymptoms: false, sleptBadly: false))
        XCTAssertEqual(r.level, .listeningOnly); XCTAssertTrue(r.isRed); XCTAssertFalse(r.escalate.isEmpty)
        XCTAssertTrue(r.noNewMaterial); XCTAssertTrue(r.noTempoIncrease)
    }
    func testCarryOverIsAlsoRed() {
        XCTAssertTrue(SafetyGate.route(CheckIn(hands: .carriedOver, voice: .fine, earsSymptoms: false, sleptBadly: false)).isRed)
    }
    func testHoarseTwoWeeksBlocksSingingAndEscalates() {
        let r = SafetyGate.route(CheckIn(hands: .fine, voice: .hoarseTwoWeeks, earsSymptoms: false, sleptBadly: false))
        XCTAssertTrue(r.noSinging); XCTAssertTrue(r.escalate.contains { $0.contains("laryngologist") })
    }
    func testEarSymptomsDowngradeAndEscalate() {
        let r = SafetyGate.route(CheckIn(hands: .fine, voice: .fine, earsSymptoms: true, sleptBadly: false))
        XCTAssertEqual(r.level, .light); XCTAssertTrue(r.noTempoIncrease); XCTAssertTrue(r.isRed)
    }
    func testBadSleepIsLightNoNew() {
        let r = SafetyGate.route(CheckIn(hands: .fine, voice: .fine, earsSymptoms: false, sleptBadly: true))
        XCTAssertEqual(r.level, .light); XCTAssertTrue(r.noNewMaterial); XCTAssertFalse(r.isRed)
    }
    func testBreakTimers() {
        XCTAssertFalse(SafetyGate.breakDue(elapsedMinutes: 45, fastWork: false, headphones: false, singingMinutes: 0).isEmpty)
        XCTAssertFalse(SafetyGate.breakDue(elapsedMinutes: 20, fastWork: true, headphones: false, singingMinutes: 0).isEmpty)
        XCTAssertTrue(SafetyGate.breakDue(elapsedMinutes: 20, fastWork: false, headphones: false, singingMinutes: 0).isEmpty)
        XCTAssertTrue(SafetyGate.breakDue(elapsedMinutes: 60, fastWork: false, headphones: true, singingMinutes: 0).contains { $0.hasPrefix("Ears") })
        XCTAssertTrue(SafetyGate.breakDue(elapsedMinutes: 30, fastWork: false, headphones: false, singingMinutes: 90).contains { $0.hasPrefix("Voice") })
    }
    func testNIOSH() {
        XCTAssertEqual(SafetyGate.nioshSafeMinutes(dBA: 85), 480, accuracy: 0.1)
        XCTAssertEqual(SafetyGate.nioshSafeMinutes(dBA: 88), 240, accuracy: 0.1)
        XCTAssertLessThanOrEqual(SafetyGate.defaultVolumeFraction, 0.6)
    }
}
