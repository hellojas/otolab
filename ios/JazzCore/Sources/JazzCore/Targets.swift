// Targets.swift — what to play over a chord. The concept engine behind every
// exercise: for a chord (and its neighbours) it writes the target tones a
// concept asks for, labels each as an interval over the chord, and grades a
// played or sung note against the set. Pure; tested on Linux.

import Foundation

/// The practice concepts, in the order of the curriculum spine.
public enum Concept: String, Codable, CaseIterable, Identifiable, Sendable {
    case guideTones        // 3 & 7
    case guideLine         // one voice-led guide tone per chord
    case arpeggio          // 1 3 5 7, ascending
    case arpeggio9         // 3 5 7 9
    case digital1235       // 1-2-3-5 (Coltrane cell)
    case digital1353       // 1-3-5-3
    case digital5321       // 5-3-2-1
    case digital5679       // 5-6-7-9
    case enclosure         // diatonic above, chromatic below, target (the 3rd) on the beat
    case chordScale        // the chord's scale, root to 7th
    case harrisSixthDim    // Barry Harris 6th-diminished scale (major / minor)
    case harrisDominant    // Barry Harris descending dominant bebop scale
    case pentatonic
    case upperStructure    // tensions 9 · 11 · 13 (dominants: the altered colours)
    case triadPair         // two triads that fit the chord
    case walkingBass       // root · 3rd · 5th · chromatic approach
    case root

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .guideTones: return "Guide tones · 3 & 7"
        case .guideLine: return "Guide-tone line · voice-led"
        case .arpeggio: return "Arpeggio · 1 3 5 7"
        case .arpeggio9: return "Arpeggio · 3 5 7 9"
        case .digital1235: return "Digital pattern · 1-2-3-5"
        case .digital1353: return "Digital pattern · 1-3-5-3"
        case .digital5321: return "Digital pattern · 5-3-2-1"
        case .digital5679: return "Digital pattern · 5-6-7-9"
        case .enclosure: return "Enclosure · target on the beat"
        case .chordScale: return "Chord scale"
        case .harrisSixthDim: return "Barry Harris · 6th-diminished scale"
        case .harrisDominant: return "Barry Harris · descending dominant"
        case .pentatonic: return "Pentatonic"
        case .upperStructure: return "Upper structure · 9 11 13"
        case .triadPair: return "Triad pair"
        case .walkingBass: return "Walking bass"
        case .root: return "Root"
        }
    }

    /// Short description for the concept card.
    public var blurb: String {
        switch self {
        case .guideTones: return "The 3rd and 7th of each chord — the notes that carry the quality and voice-lead the changes. The recommended start."
        case .guideLine: return "One guide tone per chord, the nearest to the last: the smoothest line through the tune (3→7 / 7→3)."
        case .arpeggio: return "Spell each chord up from the root. Land a chord tone on beat 1 — never run it mechanically."
        case .arpeggio9: return "The upper arpeggio: 3-5-7-9, the rootless shape a comping pianist hears."
        case .digital1235: return "The Coltrane cell. One pattern at a time; think in degrees, flatten the 3rd for minor."
        case .digital1353: return "1-3-5-3 — the same cell, turned around. One pattern fluent before the next."
        case .digital5321: return "5-3-2-1 — descending cell."
        case .digital5679: return "5-6-7-9 — the cell that climbs into the 9th."
        case .enclosure: return "Surround the 3rd: diatonic step above, chromatic step below, target on the beat."
        case .chordScale: return "The scale that fits the chord, root to 7th. Chord tones on the beats."
        case .harrisSixthDim: return "Major 6 + diminished 7 alternating: chord tones land on the beats. The Harris system, stage 1."
        case .harrisDominant: return "Descending dominant with the added note between root and ♭7 so chord tones land on beats."
        case .pentatonic: return "The five-note shape that fits the chord family."
        case .upperStructure: return "The colours above the 7th. On real dominants only — not blues I7/IV7 or a backdoor ♭VII7."
        case .triadPair: return "Two triads that fit the chord (maj7: I + II; m7: ♭III + IV; 7: ♭VII + I)."
        case .walkingBass: return "Root · 3rd · 5th, then a chromatic approach into the next root."
        case .root: return "The root of every chord — the floor the changes stand on."
        }
    }

    /// Ordered concepts must be played in sequence; unordered ones in any order.
    public var ordered: Bool {
        switch self {
        case .guideTones, .upperStructure, .root, .triadPair: return false
        default: return true
        }
    }

    /// Curriculum stage (1 = guide tones … per the spine).
    public var stage: Int {
        switch self {
        case .root, .guideTones, .guideLine: return 1
        case .arpeggio, .arpeggio9: return 2
        case .digital1235, .digital1353, .digital5321, .digital5679: return 3
        case .enclosure: return 4
        case .chordScale, .harrisSixthDim, .harrisDominant, .pentatonic: return 5
        case .upperStructure, .triadPair: return 6
        case .walkingBass: return 7
        }
    }

    /// The spine order used by the planner.
    public static let spine: [Concept] = [
        .guideTones, .guideLine, .arpeggio, .arpeggio9, .digital1235, .digital1353, .digital5321, .digital5679,
        .enclosure, .chordScale, .harrisSixthDim, .harrisDominant, .pentatonic, .upperStructure, .triadPair, .walkingBass,
    ]
}

/// One target tone over a chord.
public struct Target: Hashable, Codable, Sendable {
    public var pitchClass: PitchClass
    public var interval: Int          // semitones above the chord root
    public var label: String          // "3", "♭7", "♯11", "ap↑" …
    public var midi: Int              // suggested register for display / audition
    public var beat: Double?          // for the walking bass: the beat it falls on
    public init(pitchClass: PitchClass, interval: Int, label: String, midi: Int, beat: Double? = nil) {
        self.pitchClass = mod12(pitchClass); self.interval = mod12(interval); self.label = label; self.midi = midi; self.beat = beat
    }
}

// MARK: - Scales

public enum Scales {
    static let table: [String: [Int]] = [
        "": [0, 2, 4, 5, 7, 9, 11], "maj7": [0, 2, 4, 5, 7, 9, 11], "6": [0, 2, 4, 5, 7, 9, 11],
        "maj9": [0, 2, 4, 5, 7, 9, 11], "maj7#11": [0, 2, 4, 6, 7, 9, 11], "add9": [0, 2, 4, 5, 7, 9, 11],
        "6/9": [0, 2, 4, 5, 7, 9, 11], "sus2": [0, 2, 4, 5, 7, 9, 11],
        "sus4": [0, 2, 4, 5, 7, 9, 10], "7sus4": [0, 2, 4, 5, 7, 9, 10],
        "m": [0, 2, 3, 5, 7, 9, 10], "m7": [0, 2, 3, 5, 7, 9, 10], "m9": [0, 2, 3, 5, 7, 9, 10],
        "m6": [0, 2, 3, 5, 7, 9, 11], "m11": [0, 2, 3, 5, 7, 9, 10], "madd9": [0, 2, 3, 5, 7, 9, 10],
        "mMaj7": [0, 2, 3, 5, 7, 9, 11],
        "7": [0, 2, 4, 5, 7, 9, 10], "9": [0, 2, 4, 5, 7, 9, 10], "13": [0, 2, 4, 5, 7, 9, 10],
        "7b9": [0, 1, 3, 4, 6, 7, 10], "7#9": [0, 1, 3, 4, 6, 8, 10], "7alt": [0, 1, 3, 4, 6, 8, 10],
        "7#11": [0, 2, 4, 6, 7, 9, 10], "7b13": [0, 2, 4, 5, 7, 8, 10],
        "7b5": [0, 2, 4, 6, 8, 10], "7#5": [0, 2, 4, 6, 8, 10],
        "m7b5": [0, 2, 3, 5, 6, 8, 10], "dim7": [0, 2, 3, 5, 6, 8, 9, 11], "dim": [0, 2, 3, 5, 6, 8, 9, 11],
        "aug": [0, 2, 4, 6, 8, 10], "maj7#5": [0, 2, 4, 6, 8, 9, 11],
    ]
    /// The chord scale for a quality (intervals above the root).
    public static func chordScale(_ q: ChordQuality) -> [Int] {
        if let s = table[q.name] { return s }
        switch q.family {
        case .minor: return table["m7"]!
        case .dominant: return table["7"]!
        case .halfDiminished: return table["m7b5"]!
        case .diminished: return table["dim7"]!
        case .major: return table[""]!
        }
    }

    /// Barry Harris 6th-diminished scale: major 6 chord + the diminished 7 a half
    /// step above its root, alternating — eight notes, chord tones on the beats.
    public static let majorSixthDiminished: [Int] = [0, 2, 4, 5, 7, 8, 9, 11]
    /// Minor 6th-diminished: minor 6 + diminished.
    public static let minorSixthDiminished: [Int] = [0, 2, 3, 5, 7, 8, 9, 11]
    /// Harris descending dominant: mixolydian with the added major 7th between root and ♭7.
    public static let dominantBebopDescending: [Int] = [12, 11, 10, 9, 7, 5, 4, 2]

    public static func pentatonic(_ q: ChordQuality) -> [Int] {
        switch q.name {
        case "dim", "dim7": return [0, 3, 6, 9]
        case "m7b5": return [0, 3, 5, 6, 10]
        case "aug", "maj7#5": return [0, 2, 4, 8, 9]
        default: break
        }
        switch q.family {
        case .minor, .halfDiminished, .diminished: return [0, 3, 5, 7, 10]
        case .dominant:
            if q.isAltered { return [1, 4, 6, 8, 10] }
            if q.name.contains("#11") { return [0, 2, 4, 6, 10] }
            return [0, 2, 4, 7, 10]
        case .major: return [0, 2, 4, 7, 9]
        }
    }
}

// MARK: - Interval labels

public enum IntervalLabel {
    public static func label(_ iv: Int, over q: ChordQuality) -> String {
        let ivs = q.intervals
        let has = { (x: Int) in ivs.contains(x) }
        switch mod12(iv) {
        case 0: return "R"
        case 1: return "♭9"
        case 2: return q.name.hasPrefix("sus2") ? "2" : "9"
        case 3: return has(4) ? "♯9" : "♭3"
        case 4: return "3"
        case 5: return q.name.contains("sus") ? "4" : "11"
        case 6: return has(6) && !has(7) ? "♭5" : "♯11"
        case 7: return "5"
        case 8: return has(8) && !has(7) ? "♯5" : "♭13"
        case 9: return q.name == "dim7" ? "♭♭7" : (has(9) && !has(10) && !has(11)) ? "6" : "13"
        case 10: return "♭7"
        default: return "7"
        }
    }
}

// MARK: - The engine

public enum TargetEngine {
    static func make(_ chord: Chord, _ iv: Int, midi: Int, beat: Double? = nil) -> Target {
        Target(pitchClass: chord.root + iv, interval: iv, label: IntervalLabel.label(iv, over: chord.quality), midi: midi, beat: beat)
    }

    /// Upper-structure tensions for a chord (never a basic chord tone).
    public static func tensions(_ chord: Chord) -> [Int] {
        let q = chord.quality
        var set: [Int]
        switch q.name {
        case "dim", "dim7": set = [2, 5, 8, 11]
        case "m7b5": set = [2, 5, 8]
        default:
            switch q.family {
            case .minor: set = [2, 5, 9]
            case .dominant:
                if q.name == "7b9" { set = [1, 3, 6, 9] }
                else if q.isAltered { set = [1, 3, 6, 8] }
                else if q.name.contains("#11") { set = [2, 6, 9] }
                else { set = [2, 9] }
            default: set = [2, 6, 9]
            }
        }
        let basic = Set(chord.basicToneIntervals)
        return set.filter { !basic.contains($0) }
    }

    /// Triad pair roots/qualities for a chord: (interval of triad root, intervals of the triad).
    public static func triadPair(_ chord: Chord) -> [[Int]] {
        let major = [0, 4, 7], minor = [0, 3, 7]
        func at(_ r: Int, _ t: [Int]) -> [Int] { t.map { mod12(r + $0) } }
        switch chord.quality.family {
        case .major: return [at(0, major), at(2, major)]                 // I + II
        case .minor: return [at(3, major), at(5, major)]                 // ♭III + IV
        case .dominant:
            if chord.quality.isAltered { return [at(6, major), at(8, major)] }   // ♭5 + ♭13 (altered pair)
            return [at(10, major), at(0, major)]                          // ♭VII + I
        case .halfDiminished: return [at(3, minor), at(6, major)]
        case .diminished: return [at(0, minor), at(6, minor)]
        }
    }

    /// Walking bass over one chord: root, 3rd, 5th… then a half-step approach into the next root.
    public static func walkingBass(_ chord: Chord, beats: Double, next: Chord?) -> [Target] {
        let n = max(1, Int(beats.rounded(.down)))
        let basic = chord.basicToneIntervals
        let third = basic.count > 1 ? basic[1] : 4
        let fifth = basic.count > 2 ? basic[2] : 7
        let seventh = basic.count > 3 ? basic[3] : 10
        let rootMidi = placeAbove(chord.root, 36)
        func tone(_ iv: Int, _ b: Int) -> Target { make(chord, iv, midi: clampOctaves(rootMidi + iv, 28, 55), beat: Double(b)) }
        if n == 1 { return [tone(0, 0)] }
        if n == 2 { return [tone(0, 0), tone(fifth, 1)] }
        var out = [tone(0, 0)]
        let cycle = [third, fifth, seventh, fifth]
        for b in 1..<(n - 1) { out.append(tone(cycle[(b - 1) % cycle.count], b)) }
        let nextRoot = next?.root ?? chord.root
        let chordPcs = Set(basic.map { mod12(chord.root + $0) })
        let below = mod12(nextRoot - 1), above = mod12(nextRoot + 1)
        let appPc = (chordPcs.contains(below) && !chordPcs.contains(above)) ? above : below
        let prevMidi = out.last!.midi
        let appMidi = clampOctaves(nearestMidi(appPc, to: prevMidi), 28, 55)
        out.append(Target(pitchClass: appPc, interval: appPc - chord.root, label: appPc == below ? "ap↑" : "ap↓", midi: appMidi, beat: Double(n - 1)))
        return out
    }

    /// One guide tone for a chord, nearest to `prevMidi` (voice-led line).
    public static func guideLineTarget(_ chord: Chord, prevMidi: Int?) -> Target {
        let ref = prevMidi ?? 67
        var best: (iv: Int, midi: Int)? = nil
        for iv in chord.guideToneIntervals {
            let m = nearestMidi(chord.root + iv, to: ref)
            if best == nil || abs(m - ref) < abs(best!.midi - ref) { best = (iv, m) }
        }
        let b = best ?? (0, nearestMidi(chord.root, to: ref))
        let midi = clampOctaves(b.midi, 58, 81)
        return make(chord, b.iv, midi: midi)
    }

    /// Targets for `concept` over `chord`. `prev` is the previous target's MIDI
    /// (guide line), `next` the following chord (walking bass, enclosure direction).
    public static func targets(_ concept: Concept, over chord: Chord, beats: Double = 4, prevMidi: Int? = nil, next: Chord? = nil) -> [Target] {
        let lo = placeAbove(chord.root, 58)     // B♭3..A4: a mid register
        func stack(_ ivs: [Int]) -> [Target] {  // ascending from the root
            var last = lo - 1
            return ivs.map { iv in
                var m = lo + mod12(iv)
                while m <= last { m += 12 }
                last = m
                return make(chord, iv, midi: m)
            }
        }
        func band(_ ivs: [Int]) -> [Target] { ivs.map { make(chord, $0, midi: clampOctaves(lo + mod12($0), 60, 74)) } }
        func degrees(_ degs: [Int]) -> [Target] {
            // digital patterns in scale degrees: 1 2 3 5 6 7 9 of the chord scale
            let scale = Scales.chordScale(chord.quality)
            let ivs = degs.map { d -> Int in
                let idx = (d - 1) % 7
                let oct = (d - 1) / 7
                return scale[min(idx, scale.count - 1)] + 12 * oct
            }
            var out: [Target] = []
            for iv in ivs { out.append(make(chord, iv, midi: lo + iv)) }
            return out
        }
        switch concept {
        case .root: return [make(chord, 0, midi: lo)]
        case .guideTones: return band(chord.guideToneIntervals)
        case .guideLine: return [guideLineTarget(chord, prevMidi: prevMidi)]
        case .arpeggio: return stack(chord.basicToneIntervals)
        case .arpeggio9:
            let b = chord.basicToneIntervals
            return stack(Array(b.dropFirst()) + [chord.quality.isAltered ? (chord.quality.name == "7#9" ? 15 : 13) : 14])
        case .digital1235: return degrees([1, 2, 3, 5])
        case .digital1353: return degrees([1, 3, 5, 3])
        case .digital5321: return degrees([5, 3, 2, 1])
        case .digital5679: return degrees([5, 6, 7, 9])
        case .enclosure:
            let t = chord.third ?? 4
            let scale = Scales.chordScale(chord.quality)
            let aboveIv = scale.first { $0 > t } ?? (t + 2)
            let target = lo + t
            return [make(chord, aboveIv, midi: lo + aboveIv), make(chord, t - 1, midi: target - 1), make(chord, t, midi: target)]
        case .chordScale: return stack(Scales.chordScale(chord.quality))
        case .harrisSixthDim:
            let s = chord.quality.family == .minor ? Scales.minorSixthDiminished : Scales.majorSixthDiminished
            return stack(s)
        case .harrisDominant:
            var m = lo + 12
            return Scales.dominantBebopDescending.map { iv in
                let t = make(chord, iv, midi: m - (12 - iv)); m = t.midi + (12 - iv); return t
            }.map { $0 }
        case .pentatonic: return stack(Scales.pentatonic(chord.quality))
        case .upperStructure: return band(tensions(chord))
        case .triadPair:
            let pair = triadPair(chord)
            return pair.flatMap { tri in stack(tri.map { mod12($0 - chord.root) }) }
        case .walkingBass: return walkingBass(chord, beats: beats, next: next)
        }
    }

    /// Targets for every chord in a chart's timeline, with voice-leading context.
    public static func targets(_ concept: Concept, over chart: Chart) -> [[Target]] {
        let tl = chart.timeline
        var out: [[Target]] = []
        var prev: Int? = nil
        for (i, tc) in tl.enumerated() {
            let next = tl.isEmpty ? nil : tl[(i + 1) % tl.count].chord
            let ts = targets(concept, over: tc.chord, beats: tc.duration, prevMidi: prev, next: next)
            prev = ts.last?.midi
            out.append(ts)
        }
        return out
    }
}

// MARK: - Grading

public enum NoteResult: String, Sendable { case hit, again, miss }

/// Tracks one chord: which targets are hit, strays, and (ordered) which is due next.
public struct ChordSession: Sendable {
    public let targets: [Target]
    public let ordered: Bool
    public private(set) var hits: Set<Int> = []
    public private(set) var misses: Int = 0
    public private(set) var nextIndex: Int = 0
    public private(set) var log: [(midi: Int, result: NoteResult)] = []

    public init(targets: [Target], ordered: Bool) {
        self.targets = targets; self.ordered = ordered
    }
    public var complete: Bool { hits.count >= targets.count }
    /// All targets found with at most one stray per two targets.
    public var passed: Bool { complete && misses <= targets.count / 2 }

    /// Grade one played/sung note by pitch class. "again" = an already-hit target, neutral.
    @discardableResult
    public mutating func grade(midi: Int) -> (result: NoteResult, index: Int) {
        let pc = mod12(midi)
        let hitIdx = hits.first { targets[$0].pitchClass == pc }
        if ordered {
            if nextIndex < targets.count, targets[nextIndex].pitchClass == pc {
                hits.insert(nextIndex); nextIndex += 1
                log.append((midi, .hit)); return (.hit, nextIndex - 1)
            }
            if let h = hitIdx { log.append((midi, .again)); return (.again, h) }
            misses += 1; log.append((midi, .miss)); return (.miss, nextIndex)
        }
        if let idx = targets.indices.first(where: { targets[$0].pitchClass == pc && !hits.contains($0) }) {
            hits.insert(idx); log.append((midi, .hit)); return (.hit, idx)
        }
        if let h = hitIdx { log.append((midi, .again)); return (.again, h) }
        misses += 1; log.append((midi, .miss)); return (.miss, -1)
    }
}
