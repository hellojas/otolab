// Progression.swift — the one-variable rule and the documented triggers.
// Key, tempo or concept changes one at a time, never two; every change is
// logged old → new with its trigger and reason (adaptation transparency).
// Thresholds are labelled by evidence grade and user-overridable.

import Foundation

public enum Evidence: String, Codable, Sendable {
    case verified = "V", single = "S", inferred = "I"
    public var label: String { "[\(rawValue)]" }
}

/// Tunable thresholds, each with its evidence label.
public struct ProgressionRules: Codable, Hashable, Sendable {
    public var cleanRepsToAdvance: Int = 2            // MemoRep: twice in a row from memory [S]
    public var tempoStepBPM: Int = 4                  // ~4 BPM per step [S]; 2–5 rule of thumb [I]
    public var keysCleanToUnlockNext: Int = 3         // NoteAfterNote: 3 keys clean → next formula [S]
    public var tempoFloorBPM: Int = 80                // assessment floor [I]
    public var maxNewKeysPerDay: Int = 1              // [I]
    public var reassessWeeks: Int = 6                 // 4–8 weeks, borrowed from strength/assessment practice [I]
    public var keyOrder: KeyOrder = KeyOrder.cycleOfFourths

    public init() {}
    public static let evidence: [String: Evidence] = [
        "cleanRepsToAdvance": .single, "tempoStepBPM": .single, "keysCleanToUnlockNext": .single,
        "tempoFloorBPM": .inferred, "maxNewKeysPerDay": .inferred, "reassessWeeks": .inferred,
    ]
}

public enum KeyOrder: String, Codable, CaseIterable, Sendable {
    case cycleOfFourths, chromatic
    public var keys: [PitchClass] { self == .cycleOfFourths ? JazzCore.cycleOfFourths : JazzCore.chromaticKeys }
    public var label: String { self == .cycleOfFourths ? "cycle of fourths" : "chromatic" }
}

/// What a progression step changes — exactly one of these.
public enum Lever: String, Codable, Sendable { case key, tempo, concept, chunk, hold, rest }

public enum Trigger: String, Codable, Sendable {
    case twiceInARow        // chunk played clean from memory twice → move on
    case threeKeysClean     // formula clean in N keys → next formula
    case cleanAtTempo       // all notes clean at current tempo → +step BPM offered
    case sungThenPlayed     // phrase fluent sung then played → next phrase / key
    case reviewDue
    case reassessment
    case safetyDowngrade
    case userOverride
}

/// A transparent change-log entry: old → new, the trigger, and why.
public struct ChangeLogEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var item: String          // "Autumn Leaves · guide tones"
    public var lever: Lever
    public var from: String
    public var to: String
    public var trigger: Trigger
    public var why: String
    public init(date: Date = Date(), item: String, lever: Lever, from: String, to: String, trigger: Trigger, why: String) {
        self.id = UUID(); self.date = date; self.item = item; self.lever = lever; self.from = from; self.to = to; self.trigger = trigger; self.why = why
    }
}

/// The state of one concept-on-a-chart item and the rules for moving it on.
public struct ItemProgress: Codable, Hashable, Sendable {
    public var keyIndex: Int = 0                 // position in the key order
    public var tempo: Int
    public var cleanStreak: Int = 0              // consecutive clean takes at this key + tempo
    public var cleanKeys: Set<PitchClass> = []   // keys clean at least once at tempo
    public var cleanTempoByKey: [Int: Int] = [:] // key pc → best clean tempo
    public var takes: Int = 0

    public init(tempo: Int) { self.tempo = tempo }
}

public struct ProgressionOffer: Hashable, Sendable {
    public var lever: Lever
    public var from: String
    public var to: String
    public var trigger: Trigger
    public var why: String
}

public enum ProgressionEngine {
    /// Record a take and return what (if anything) the rules now offer. Only ONE
    /// lever is ever offered; key before tempo (the key cycle is the primary metric).
    public static func afterTake(clean: Bool, item: inout ItemProgress, rules: ProgressionRules,
                                 keysDoneToday: Int, redDay: Bool) -> ProgressionOffer? {
        item.takes += 1
        let key = rules.keyOrder.keys[item.keyIndex % 12]
        guard clean else { item.cleanStreak = 0; return nil }
        item.cleanStreak += 1
        item.cleanKeys.insert(key)
        item.cleanTempoByKey[key] = max(item.cleanTempoByKey[key] ?? 0, item.tempo)
        guard item.cleanStreak >= rules.cleanRepsToAdvance else { return nil }

        let keyName = pcName(key, flats: Key(tonic: key).usesFlats)
        // next key first, if the day allows another new key
        if item.keyIndex < 11, keysDoneToday < rules.maxNewKeysPerDay {
            let next = rules.keyOrder.keys[item.keyIndex + 1]
            return ProgressionOffer(lever: .key, from: keyName, to: pcName(next, flats: Key(tonic: next).usesFlats),
                                    trigger: .twiceInARow,
                                    why: "clean \(rules.cleanRepsToAdvance)× in a row in \(keyName) — one new key per day \(Evidence.inferred.label)")
        }
        // otherwise a tempo step — never on a red check-in day
        if !redDay {
            return ProgressionOffer(lever: .tempo, from: "\(item.tempo) BPM", to: "\(item.tempo + rules.tempoStepBPM) BPM",
                                    trigger: .cleanAtTempo,
                                    why: "clean at \(item.tempo) in \(keyName) — +\(rules.tempoStepBPM) BPM per clean step \(Evidence.single.label)")
        }
        return ProgressionOffer(lever: .hold, from: "\(item.tempo) BPM", to: "\(item.tempo) BPM", trigger: .safetyDowngrade,
                                why: "red check-in today — no tempo increase; hold and consolidate")
    }

    /// Apply an accepted offer. Exactly one field changes.
    public static func apply(_ offer: ProgressionOffer, to item: inout ItemProgress, rules: ProgressionRules) {
        switch offer.lever {
        case .key: item.keyIndex = min(11, item.keyIndex + 1); item.cleanStreak = 0
        case .tempo: item.tempo += rules.tempoStepBPM; item.cleanStreak = 0
        default: break
        }
    }

    /// The next-formula gate: the concept is "clean in N keys".
    public static func unlocksNextConcept(_ item: ItemProgress, rules: ProgressionRules) -> Bool {
        item.cleanKeys.count >= rules.keysCleanToUnlockNext
    }
}
