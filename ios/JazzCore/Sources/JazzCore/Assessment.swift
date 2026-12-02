// Assessment.swift — onboarding without a max-effort test: two-question
// welcome (instrument → what to practise) and the five-step assessment
// (sing-back, guide-tone cycle, tempo from 80, a tune, time). The furthest
// clean key round the cycle is the starting key — the assessment is the first
// rung of the ladder, not a separate test.

import Foundation

public enum Instrument: String, Codable, CaseIterable, Identifiable, Sendable {
    case piano, voice, altoSax, tenorSax, trumpet, clarinet, guitar, bass, trombone, flute
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .piano: return "Piano"; case .voice: return "Voice"; case .altoSax: return "Alto sax"; case .tenorSax: return "Tenor sax"
        case .trumpet: return "Trumpet"; case .clarinet: return "Clarinet"; case .guitar: return "Guitar"; case .bass: return "Bass"
        case .trombone: return "Trombone"; case .flute: return "Flute"
        }
    }
    public var transposition: Transposition {
        switch self {
        case .altoSax: return .eFlat
        case .tenorSax, .trumpet, .clarinet: return .bFlat
        case .bass: return .bassClef8vb
        default: return .concert
        }
    }
    public var inputKind: InputKind {
        switch self {
        case .piano: return .pianoOneHand; case .voice: return .voice; case .altoSax, .tenorSax: return .sax
        case .trumpet, .trombone: return .trumpet; case .guitar: return .guitar; case .bass: return .bass; case .clarinet, .flute: return .sax
        }
    }
    /// Polyphonic + pedal + ringing: mic checking is one hand, pedal up, or off.
    public var micIsHard: Bool { self == .piano || self == .guitar }
    public var isSingleLine: Bool { !micIsHard }
}

public enum PracticeGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case guideTones, arpeggios, patterns, bebop, comping, tune, transcription, ear
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .guideTones: return "Guide tones over ii–V–I (recommended start)"
        case .arpeggios: return "Arpeggios / chord tones"
        case .patterns: return "Digital patterns & enclosures"
        case .bebop: return "Bebop / Barry Harris scales"
        case .comping: return "Comping & voicings"
        case .tune: return "A standard, deeply"
        case .transcription: return "Transcription"
        case .ear: return "Ear training"
        }
    }
    public var startingConcept: Concept {
        switch self {
        case .guideTones, .comping, .tune, .transcription, .ear: return .guideTones
        case .arpeggios: return .arpeggio
        case .patterns: return .digital1235
        case .bebop: return .harrisSixthDim
        }
    }
}

public struct AssessmentResult: Codable, Hashable, Sendable {
    public var singBackPassed: Bool?             // 3/4 notes within a semitone
    public var guideToneCleanKeys: [PitchClass]  // in cycle order, consecutive from C
    public var startingTempo: Int = 80
    public var firstTune: String?                // chart id or a user-named tune
    public var minutesPerDay: Int = 30
    public var practiceDays: Set<Int> = [2, 3, 4, 5, 6, 7]
    public var classWeekday: Int? = nil
    public init() { guideToneCleanKeys = [] }

    /// The furthest clean key round the cycle (C → F → B♭ …): the starting key.
    public var startingKey: PitchClass { guideToneCleanKeys.last ?? 0 }
    public var startingKeyIndex: Int { max(0, guideToneCleanKeys.count - 1) }
    public var level: Level {
        if guideToneCleanKeys.count >= 9 { return .advanced }
        if guideToneCleanKeys.count >= 4 { return .intermediate }
        return .beginner
    }
    /// Fail the sing-back → start with functional scale-degree drills in one key, not guide tones over changes.
    public var startsWithEarOnly: Bool { singBackPassed == false }
}

public enum Assessment {
    /// The sing-back phrase: scale degrees 1-2-3-5 in C, in a comfortable range.
    public static let singBackPhrase: [Int] = [60, 62, 64, 67]

    /// Pass = at least 3 of 4 sung notes within a semitone of the target (octave-free).
    public static func singBackPassed(sung: [Int], target: [Int] = singBackPhrase) -> Bool {
        var ok = 0
        for (i, t) in target.enumerated() where i < sung.count {
            let d = abs(mod12(sung[i] - t))
            if d <= 1 || d >= 11 { ok += 1 }
        }
        return ok >= 3
    }

    /// Weekly template from time available.
    public static func template(minutesPerDay: Int) -> String {
        switch minutesPerDay {
        case ..<12: return "10-min ear-only days"
        case ..<25: return "15-min sessions (one concept + ear)"
        case ..<40: return "30-min sessions (Ziricote shape)"
        default: return "45–60-min sessions (technique / ear / repertoire / transcription)"
        }
    }

    /// Build the planner input from an assessment.
    public static func plannerInput(_ a: AssessmentResult, goal: PracticeGoal, instrument: Instrument) -> PlannerInput {
        var p = PlannerInput()
        p.minutesPerDay = a.minutesPerDay
        p.practiceWeekdays = a.practiceDays
        p.classWeekday = a.classWeekday
        if let rest = (1...7).first(where: { !a.practiceDays.contains($0) }) { p.restWeekday = rest }
        p.level = a.level
        p.currentConcept = a.startsWithEarOnly ? .guideTones : goal.startingConcept
        p.conceptKeysClean = a.guideToneCleanKeys.count
        p.tuneID = a.firstTune ?? "ex-blues-basic"
        p.earDrill = a.startsWithEarOnly ? "functional · scale degrees in C (start here)" : "functional · scale degrees"
        return p
    }
}
