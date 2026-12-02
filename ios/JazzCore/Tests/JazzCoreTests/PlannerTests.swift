import XCTest
@testable import JazzCore

final class PlannerTests: XCTestCase {
    func testWeekHasRestDayAndLightClassDay() {
        var input = PlannerInput(); input.classWeekday = 3; input.restWeekday = 1
        let w = Planner.makeWeek(input)
        XCTAssertEqual(w.days.count, 7)
        XCTAssertEqual(w.days[0].type, .rest)
        let tue = w.days.first { $0.weekday == 3 }!
        XCTAssertEqual(tue.type, .classDay); XCTAssertFalse(tue.introducesNewConcept)
        XCTAssertTrue(Planner.violations(w.days, classWeekday: 3).isEmpty)
    }
    func testOnlyOneNewConceptPerWeek() {
        var input = PlannerInput(); input.conceptKeysClean = 0
        let w = Planner.makeWeek(input)
        XCTAssertEqual(w.days.filter { $0.introducesNewConcept }.count, 1)
    }
    func testPerformanceWeekHasNoConceptBlocks() {
        var input = PlannerInput(); input.performanceWeek = true
        let w = Planner.makeWeek(input)
        XCTAssertFalse(w.days.flatMap { $0.blocks }.contains { $0.kind == .concept })
        XCTAssertFalse(w.warnings.isEmpty)
    }
    func testEarOnlyForTenMinutes() {
        var input = PlannerInput(); input.minutesPerDay = 10
        let w = Planner.makeWeek(input)
        XCTAssertEqual(w.days.first { $0.weekday == 2 }!.type, .earOnly)
    }
    func testViolationsDetectMissingRestAndNewConceptOnClassDay() {
        var input = PlannerInput(); input.classWeekday = 3
        var days = Planner.makeWeek(input).days
        days = Planner.swap(days, 2, 3)   // Monday's new-concept session moves onto class day
        let v = Planner.violations(days, classWeekday: 3)
        XCTAssertTrue(v.contains { $0.contains("class day") })
        days[0].type = .full
        XCTAssertTrue(Planner.violations(days, classWeekday: 3).contains { $0.contains("rest day") })
    }
    func testRedDayViolation() {
        let days = Planner.makeWeek(PlannerInput()).days
        XCTAssertTrue(Planner.violations(days, classWeekday: nil, redWeekdays: [4]).contains { $0.contains("Red") })
    }
}
