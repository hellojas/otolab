// Models.swift — SwiftData records. JazzCore value types are stored as JSON
// blobs so the schema stays small and CloudKit-compatible (every property has
// a default; no unique constraints).

import Foundation
import SwiftData
import JazzCore

enum JSON {
    static func encode<T: Encodable>(_ v: T) -> Data { (try? JSONEncoder().encode(v)) ?? Data() }
    static func decode<T: Decodable>(_ t: T.Type, _ d: Data) -> T? { try? JSONDecoder().decode(t, from: d) }
}

@Model final class Profile {
    var createdAt: Date = Date()
    var instrumentRaw: String = Instrument.piano.rawValue
    var goalRaw: String = PracticeGoal.guideTones.rawValue
    var onboarded: Bool = false
    var assessmentData: Data = Data()
    var rulesData: Data = Data()
    var reviewScheduleData: Data = Data()
    var plannerData: Data = Data()
    var lastReassessment: Date = Date()
    var volumeCap: Double = 0.6
    var micChecksEnabled: Bool = false
    var showPitchTrace: Bool = false            // live trace OFF by default (PRD must-not)
    var concertPitchDisplay: Bool = false       // show concert instead of written for transposers
    var sessionsSinceClassWarning: Int = 0

    init() {}

    var instrument: Instrument { get { Instrument(rawValue: instrumentRaw) ?? .piano } set { instrumentRaw = newValue.rawValue } }
    var goal: PracticeGoal { get { PracticeGoal(rawValue: goalRaw) ?? .guideTones } set { goalRaw = newValue.rawValue } }
    var assessment: AssessmentResult { get { JSON.decode(AssessmentResult.self, assessmentData) ?? AssessmentResult() } set { assessmentData = JSON.encode(newValue) } }
    var rules: ProgressionRules { get { JSON.decode(ProgressionRules.self, rulesData) ?? ProgressionRules() } set { rulesData = JSON.encode(newValue) } }
    var reviewSchedule: ReviewSchedule { get { JSON.decode(ReviewSchedule.self, reviewScheduleData) ?? .practitioner } set { reviewScheduleData = JSON.encode(newValue) } }
    var planner: PlannerInput { get { JSON.decode(PlannerInput.self, plannerData) ?? PlannerInput() } set { plannerData = JSON.encode(newValue) } }
    var reassessmentDue: Bool {
        let weeks = Calendar.current.dateComponents([.weekOfYear], from: lastReassessment, to: Date()).weekOfYear ?? 0
        return onboarded && weeks >= rules.reassessWeeks
    }
}

/// One concept on one chart (or chunk of a chart): the unit progression and review track.
@Model final class PracticeItem {
    var chartID: String = "ex-251"
    var conceptRaw: String = Concept.guideTones.rawValue
    var barRangeLo: Int = -1                    // -1 = whole chart
    var barRangeHi: Int = -1
    var progressData: Data = Data()
    var matrixData: Data = Data()
    var createdAt: Date = Date()
    var lastPracticed: Date? = nil
    var archived: Bool = false

    init(chartID: String, concept: Concept, tempo: Int) {
        self.chartID = chartID; self.conceptRaw = concept.rawValue
        self.progressData = JSON.encode(ItemProgress(tempo: tempo))
        self.matrixData = JSON.encode(KeyMatrix())
    }
    var concept: Concept { get { Concept(rawValue: conceptRaw) ?? .guideTones } set { conceptRaw = newValue.rawValue } }
    var progress: ItemProgress { get { JSON.decode(ItemProgress.self, progressData) ?? ItemProgress(tempo: 80) } set { progressData = JSON.encode(newValue) } }
    var matrix: KeyMatrix { get { JSON.decode(KeyMatrix.self, matrixData) ?? KeyMatrix() } set { matrixData = JSON.encode(newValue) } }
    var barRange: ClosedRange<Int>? { barRangeLo >= 0 && barRangeHi >= barRangeLo ? barRangeLo...barRangeHi : nil }
    var title: String { (ChartLibrary.chart(id: chartID)?.title ?? chartID) + " · " + concept.title }
}

@Model final class TakeRecord {
    var date: Date = Date()
    var chartID: String = ""
    var conceptRaw: String = ""
    var keyShift: Int = 0
    var tempo: Int = 80
    var modeRaw: String = "practice"
    var barsAttempted: Int = 0
    var barsClean: Int = 0
    var hits: Int = 0
    var misses: Int = 0
    var clean: Bool = false
    var causeRaw: String = ""                   // failed-take cause (user-chosen)
    var recoveryRaw: String = ""                // which recovery step was taken
    var sungFirst: Bool = false
    init() {}
}

@Model final class ChangeLogRecord {
    var date: Date = Date()
    var item: String = ""
    var leverRaw: String = ""
    var from: String = ""
    var to: String = ""
    var triggerRaw: String = ""
    var why: String = ""
    init() {}
    convenience init(_ e: ChangeLogEntry) {
        self.init()
        date = e.date; item = e.item; leverRaw = e.lever.rawValue; from = e.from; to = e.to; triggerRaw = e.trigger.rawValue; why = e.why
    }
}

@Model final class SessionLog {
    var date: Date = Date()
    var minutes: Int = 0
    var singOnlyMinutes: Int = 0
    var checkInData: Data = Data()
    var levelRaw: String = SessionLevel.full.rawValue
    var newKeysToday: Int = 0
    var headphoneMinutes: Int = 0
    var notes: String = ""
    init() {}
    var checkIn: CheckIn { get { JSON.decode(CheckIn.self, checkInData) ?? CheckIn() } set { checkInData = JSON.encode(newValue) } }
    var level: SessionLevel { SessionLevel(rawValue: levelRaw) ?? .full }
    var isRed: Bool { SafetyGate.route(checkIn).isRed }
}

@Model final class SavedChart {
    var chartID: String = ""
    var title: String = ""
    var source: String = ""
    var chartData: Data = Data()
    var importedAt: Date = Date()
    init(_ c: Chart) { chartID = c.id; title = c.title; source = c.source; chartData = JSON.encode(c) }
    var chart: Chart? { JSON.decode(Chart.self, chartData) }
}

/// A review chunk: a phrase, a concept in a key, a tune section.
@Model final class ReviewItem {
    var label: String = ""
    var chartID: String = ""
    var conceptRaw: String = ""
    var keyShift: Int = 0
    var barRangeLo: Int = -1
    var barRangeHi: Int = -1
    var step: Int = 0
    var due: Date = Date()
    var learnedOn: Date = Date()
    var lastReviewed: Date? = nil
    init(label: String, chartID: String, concept: Concept, keyShift: Int, range: ClosedRange<Int>?, due: Date) {
        self.label = label; self.chartID = chartID; self.conceptRaw = concept.rawValue; self.keyShift = keyShift
        self.barRangeLo = range?.lowerBound ?? -1; self.barRangeHi = range?.upperBound ?? -1; self.due = due
    }
    var concept: Concept { Concept(rawValue: conceptRaw) ?? .guideTones }
    var state: ReviewItemState { ReviewItemState(step: step, due: due) }
    var barRange: ClosedRange<Int>? { barRangeLo >= 0 ? barRangeLo...barRangeHi : nil }
}
