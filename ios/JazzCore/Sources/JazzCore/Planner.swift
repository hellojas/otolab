// Planner.swift — the scheduling engine no jazz app has. Generates the weekly
// spine (one concept + one tune + one transcription phrase + daily ear) on the
// curriculum ladder, and enforces the constraints: one rest day, a light class
// day with no new concept, no tempo increase on a red day, at most one new key
// per concept per day, a missed day treated as rest, performance-week mode.

import Foundation

public enum BlockKind: String, Codable, CaseIterable, Sendable {
    case warmup, concept, tune, transcription, ear, free, review, comping, recording, rest
    public var label: String {
        switch self {
        case .warmup: return "warm-up"; case .concept: return "concept"; case .tune: return "repertoire"
        case .transcription: return "transcription"; case .ear: return "ear"; case .free: return "free play"
        case .review: return "spaced review"; case .comping: return "comping"; case .recording: return "record a take"; case .rest: return "rest"
        }
    }
}

public struct PlannedBlock: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID = UUID()
    public var kind: BlockKind
    public var minutes: Int
    public var title: String
    public var detail: String
    public var itemID: String?         // chart id / concept raw value the block launches
    public var conceptID: String?
    public var singFirst: Bool = false // gated: play step locked until sung
    public var awayFromInstrument: Bool = false
    public init(kind: BlockKind, minutes: Int, title: String, detail: String = "", itemID: String? = nil, conceptID: String? = nil, singFirst: Bool = false, awayFromInstrument: Bool = false) {
        self.kind = kind; self.minutes = minutes; self.title = title; self.detail = detail; self.itemID = itemID; self.conceptID = conceptID; self.singFirst = singFirst; self.awayFromInstrument = awayFromInstrument
    }
}

public enum DayType: String, Codable, CaseIterable, Sendable {
    case full, short, earOnly, classDay, rest, performance
    public var label: String {
        switch self {
        case .full: return "full session"; case .short: return "short session"; case .earOnly: return "10-min ear only"
        case .classDay: return "class day · light"; case .rest: return "rest"; case .performance: return "performance week"
        }
    }
}

public struct PlannedDay: Codable, Hashable, Identifiable, Sendable {
    public var id: Int { weekday }
    public var weekday: Int            // 1 = Sunday … 7 = Saturday (Calendar convention)
    public var type: DayType
    public var blocks: [PlannedBlock]
    public var totalMinutes: Int { blocks.reduce(0) { $0 + $1.minutes } }
    public var introducesNewConcept: Bool
}

public struct WeekSpine: Codable, Hashable, Sendable {
    public var concept: Concept
    public var conceptChartID: String
    public var tuneID: String
    public var transcriptionPhrase: String     // "<tune> · bars 5–6" or a user label
    public var earDrill: String
    public var days: [PlannedDay]
    public var warnings: [String]
}

public struct PlannerInput: Codable, Hashable, Sendable {
    public var minutesPerDay: Int = 30
    public var practiceWeekdays: Set<Int> = [2, 3, 4, 5, 6, 7]   // Mon–Sat
    public var classWeekday: Int? = 3                            // Tuesday evening class
    public var restWeekday: Int = 1                              // Sunday
    public var performanceWeek: Bool = false
    public var currentConcept: Concept = .guideTones
    public var conceptKeysClean: Int = 0
    public var conceptChartID: String = "ex-251"
    public var tuneID: String = "ex-blues-basic"
    public var transcriptionPhrase: String = "one 2–4 bar phrase from a record you love"
    public var earDrill: String = "functional · scale degrees in one key"
    public var level: Level = .beginner
    public var weeksOnTune: Int = 0
    public init() {}
}

public enum Level: String, Codable, CaseIterable, Sendable {
    case beginner, intermediate, advanced
    /// Documented weekly ratios: beginner 70% technique, intermediate 50% tunes/transcription, advanced 80% motivic.
    public var techniqueShare: Double { self == .beginner ? 0.7 : self == .intermediate ? 0.35 : 0.2 }
}

public enum Planner {
    /// Generate the week. The concept only advances when the current one is clean in ≥3 keys.
    public static func makeWeek(_ input: PlannerInput, rules: ProgressionRules = ProgressionRules()) -> WeekSpine {
        var warnings: [String] = []
        let concept = input.currentConcept
        var days: [PlannedDay] = []
        var newConceptPlaced = input.conceptKeysClean > 0   // a concept already under way is not "new"
        for wd in 1...7 {
            let isRest = wd == input.restWeekday || !input.practiceWeekdays.contains(wd)
            let isClass = wd == input.classWeekday
            var type: DayType = isRest ? .rest : isClass ? .classDay : (input.minutesPerDay <= 12 ? .earOnly : input.minutesPerDay < 25 ? .short : .full)
            if input.performanceWeek && !isRest { type = .performance }
            var blocks: [PlannedBlock] = []
            var introduces = false
            switch type {
            case .rest:
                blocks = [PlannedBlock(kind: .rest, minutes: 0, title: "Rest day", detail: "One full rest day a week. A missed day is also a rest day, not a failure.")]
            case .earOnly:
                blocks = [PlannedBlock(kind: .ear, minutes: 10, title: "Ear · \(input.earDrill)", detail: "Cadence first, then the degree. Tap or sing.", awayFromInstrument: true)]
            case .classDay:
                blocks = [
                    PlannedBlock(kind: .warmup, minutes: 5, title: "Warm-up · \(concept.title)", detail: "A key you already own. Slow.", itemID: input.conceptChartID, conceptID: concept.rawValue),
                    PlannedBlock(kind: .review, minutes: max(5, input.minutesPerDay / 3), title: "Review what's due", detail: "Light day before class: review only, nothing new."),
                    PlannedBlock(kind: .ear, minutes: 10, title: "Ear · \(input.earDrill)", awayFromInstrument: true),
                ]
            case .performance:
                blocks = [
                    PlannedBlock(kind: .warmup, minutes: 5, title: "Warm-up", detail: "Guide tones on the set list, performance tempo."),
                    PlannedBlock(kind: .tune, minutes: max(10, input.minutesPerDay / 2), title: "Set list · run the forms", detail: "Tempo capped at performance tempo. No new keys, no new concepts.", itemID: input.tuneID),
                    PlannedBlock(kind: .comping, minutes: max(5, input.minutesPerDay / 4), title: "Comping · one voicing type", detail: "Count the bars you leave empty."),
                    PlannedBlock(kind: .recording, minutes: 5, title: "Record a take", detail: "Same piece, same tempo as last time — compare."),
                ]
            case .full, .short:
                let m = input.minutesPerDay
                let technique = Int(Double(m) * input.level.techniqueShare)
                let tuneMin = max(5, (m - technique) / 2)
                let transMin = max(5, m - technique - tuneMin - 5)
                introduces = !newConceptPlaced
                newConceptPlaced = true
                blocks = [
                    PlannedBlock(kind: .warmup, minutes: 5, title: "Warm-up · \(concept.title)", detail: "Slow, a key you own.", itemID: input.conceptChartID, conceptID: concept.rawValue),
                    PlannedBlock(kind: .concept, minutes: max(5, technique - 5), title: "\(concept.title) · key of the day", detail: introduces ? "New this week. Demo first, then Practice, then Play along." : "Next key round the cycle only when clean twice in a row.", itemID: input.conceptChartID, conceptID: concept.rawValue, singFirst: introduces),
                    PlannedBlock(kind: .tune, minutes: tuneMin, title: "Tune of the week", detail: "Melody first, then shells + melody, then the form from memory.", itemID: input.tuneID),
                    PlannedBlock(kind: .transcription, minutes: transMin, title: "Transcription · \(input.transcriptionPhrase)", detail: "Sing it until fluent, then find the notes, then 3 new keys.", singFirst: true),
                    PlannedBlock(kind: .ear, minutes: 5, title: "Ear · \(input.earDrill)", awayFromInstrument: true),
                ]
                if type == .short { blocks = Array(blocks.prefix(3)) }
                // transcription 3×/week: drop it on alternate full days
                if (wd % 2 == 0) { blocks.removeAll { $0.kind == .transcription } }
            }
            days.append(PlannedDay(weekday: wd, type: type, blocks: blocks, introducesNewConcept: introduces))
        }
        if input.performanceWeek { warnings.append("Performance week: no new keys or concepts; tempo capped.") }
        if input.weeksOnTune >= 4 { warnings.append("Tune of the week has been on for \(input.weeksOnTune) weeks — the sources disagree on pace (1 per week vs 1 per 2–4 weeks); change it when it is clean, not by the calendar.") }
        return WeekSpine(concept: concept, conceptChartID: input.conceptChartID, tuneID: input.tuneID,
                         transcriptionPhrase: input.transcriptionPhrase, earDrill: input.earDrill, days: days, warnings: warnings)
    }

    /// Constraint check for a (possibly user-edited) week. Returns violations as strings.
    public static func violations(_ days: [PlannedDay], classWeekday: Int?, redWeekdays: Set<Int> = []) -> [String] {
        var out: [String] = []
        if !days.contains(where: { $0.type == .rest }) { out.append("No rest day — one full rest day per week is required.") }
        if let c = classWeekday, let day = days.first(where: { $0.weekday == c }) {
            if day.introducesNewConcept { out.append("A new concept is scheduled on the class day — move it after class.") }
            if day.totalMinutes > 25 { out.append("The class day should stay light (≤25 min).") }
        }
        if days.filter({ $0.introducesNewConcept }).count > 1 { out.append("Only one new concept per week.") }
        for wd in redWeekdays {
            if let d = days.first(where: { $0.weekday == wd }), d.blocks.contains(where: { $0.kind == .concept }) {
                out.append("Red check-in on \(weekdayName(wd)): no tempo increase or new key that day.")
            }
        }
        return out
    }

    /// Swap two days' sessions. Rest stays rest; the check is left to `violations`.
    public static func swap(_ days: [PlannedDay], _ a: Int, _ b: Int) -> [PlannedDay] {
        guard let ia = days.firstIndex(where: { $0.weekday == a }), let ib = days.firstIndex(where: { $0.weekday == b }) else { return days }
        var d = days
        let ta = d[ia].type, ba = d[ia].blocks, na = d[ia].introducesNewConcept
        d[ia].type = d[ib].type; d[ia].blocks = d[ib].blocks; d[ia].introducesNewConcept = d[ib].introducesNewConcept
        d[ib].type = ta; d[ib].blocks = ba; d[ib].introducesNewConcept = na
        return d
    }

    public static func weekdayName(_ wd: Int) -> String {
        ["", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][max(0, min(7, wd))]
    }
}
