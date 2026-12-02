// Safety.swift — hearing, hands, voice. Gates are logic, not copy: the
// pre-session check-in ROUTES the session (downgrade / listening-only / stop),
// break prompts fire on timers, and red flags open an escalation screen that
// cannot be dismissed as a toast. General information only — the app never
// diagnoses.

import Foundation

public enum HandsAnswer: String, Codable, CaseIterable, Sendable {
    case fine, stiff, pain, carriedOver
    public var label: String {
        switch self {
        case .fine: return "No"
        case .stiff: return "Stiff / sore, no pain"
        case .pain: return "Pain, numbness or tingling"
        case .carriedOver: return "Symptoms carried over from yesterday"
        }
    }
}
public enum VoiceAnswer: String, Codable, CaseIterable, Sendable {
    case fine, tired, hoarseTwoWeeks
    public var label: String {
        switch self { case .fine: return "No"; case .tired: return "Tired today"; case .hoarseTwoWeeks: return "Hoarse for over 2 weeks" }
    }
}

public struct CheckIn: Codable, Hashable, Sendable {
    public var hands: HandsAnswer = .fine
    public var voice: VoiceAnswer = .fine
    public var earsSymptoms: Bool = false      // ringing / muffled / pain after the last session
    public var sleptBadly: Bool = false
    public init() {}
    public init(hands: HandsAnswer, voice: VoiceAnswer, earsSymptoms: Bool, sleptBadly: Bool) {
        self.hands = hands; self.voice = voice; self.earsSymptoms = earsSymptoms; self.sleptBadly = sleptBadly
    }
}

public enum SessionLevel: String, Codable, Sendable {
    case full            // the planned session
    case light           // review only, no new key / concept, no tempo increase
    case listeningOnly   // Demo + ear by tapping; no playing, no singing
    case stop            // no session today
}

public struct SessionRoute: Hashable, Sendable {
    public var level: SessionLevel
    public var noSinging: Bool
    public var noTempoIncrease: Bool
    public var noNewMaterial: Bool
    public var escalate: [String]         // red flags that open the escalation screen
    public var notes: [String]
    public var isRed: Bool { !escalate.isEmpty || level == .stop || level == .listeningOnly }
}

public enum SafetyGate {
    /// Route a session from the check-in. Conservative: when in doubt, under-prescribe.
    public static func route(_ c: CheckIn) -> SessionRoute {
        var level: SessionLevel = .full
        var noSinging = false, noTempo = false, noNew = false
        var escalate: [String] = [], notes: [String] = []
        switch c.hands {
        case .fine: break
        case .stiff:
            level = .light; noTempo = true
            notes.append("Stiff hands: warm up slowly, no tempo increase, break every 20 min.")
        case .pain, .carriedOver:
            level = .listeningOnly
            escalate.append("Hand pain, numbness or tingling — or symptoms into the next day — is a stop sign. Today is listening and ear work only; see a hand therapist if it persists.")
        }
        switch c.voice {
        case .fine: break
        case .tired:
            noSinging = true
            notes.append("Tired voice: no sung drills today — tap answers instead.")
        case .hoarseTwoWeeks:
            noSinging = true
            escalate.append("Hoarseness for more than two weeks: no singing, and see a laryngologist or ENT.")
        }
        if c.earsSymptoms {
            noTempo = true
            if level == .full { level = .light }
            escalate.append("Ringing, muffled hearing or ear pain after a session: lower the volume, shorten today, and see an audiologist if it recurs.")
        }
        if c.sleptBadly {
            noTempo = true; noNew = true
            if level == .full { level = .light }
            notes.append("Slept badly: review only, no new key or concept, no tempo step. Sleep consolidates motor learning.")
        }
        if level != .full { noNew = true }
        return SessionRoute(level: level, noSinging: noSinging, noTempoIncrease: noTempo || level != .full,
                            noNewMaterial: noNew, escalate: escalate, notes: notes)
    }

    // ---- timers (minutes) ----
    public static let handBreakMinutes = 45            // conservative end of 20 / 45–50 / 60 [V that ranges differ]
    public static let handBreakFastWorkMinutes = 20    // octave-heavy / fast work
    public static let headphoneWarningMinutes = 60     // 60/60 rule of thumb [S]
    public static let voiceCapMinutes = 90             // then a forced 10-min voice break [S]
    public static let voiceBreakMinutes = 10
    public static let sessionCapMinutes = 90           // deliberate-practice session length [S]
    public static let defaultVolumeFraction = 0.6      // ≤60% of maximum [V WHO advice]

    /// NIOSH: 85 dB(A) for 8 h, time halves per +3 dB.
    public static func nioshSafeMinutes(dBA: Double) -> Double {
        480 * pow(2, (85 - dBA) / 3)
    }
    /// WHO weekly budgets for personal audio.
    public static let whoWeeklyHours: [(dB: Int, hours: Double)] = [(80, 40), (85, 12.5), (90, 4), (95, 1.25), (100, 0.33)]

    /// Which break prompt is due after `elapsedMinutes` of continuous playing.
    public static func breakDue(elapsedMinutes: Int, fastWork: Bool, headphones: Bool, singingMinutes: Int) -> [String] {
        var out: [String] = []
        let hand = fastWork ? handBreakFastWorkMinutes : handBreakMinutes
        if elapsedMinutes > 0, elapsedMinutes % hand == 0 { out.append("Hands: \(hand) minutes — take 5–10 minutes away from the keys.") }
        if headphones, elapsedMinutes > 0, elapsedMinutes % headphoneWarningMinutes == 0 { out.append("Ears: an hour on headphones — lower the volume and rest your ears for a few minutes.") }
        if singingMinutes >= voiceCapMinutes { out.append("Voice: 90 minutes of singing — a 10-minute silent break is required before more.") }
        if elapsedMinutes >= sessionCapMinutes { out.append("Session: 90 minutes of focused work — that is the ceiling. Stop here.") }
        return out
    }
}
