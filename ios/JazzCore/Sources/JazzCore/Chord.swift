// Chord.swift — chord qualities, symbols (jazz shorthand), parsing and roman numerals.

import Foundation

/// A chord quality as a template of semitones above the root. `name` is the
/// canonical suffix used in charts ("m7", "maj7", "7b9" …).
public struct ChordQuality: Hashable, Codable, Sendable {
    public let name: String
    public let intervals: [Int]
    public init(_ name: String, _ intervals: [Int]) { self.name = name; self.intervals = intervals }

    public static let all: [ChordQuality] = [
        ChordQuality("", [0, 4, 7]), ChordQuality("m", [0, 3, 7]), ChordQuality("dim", [0, 3, 6]),
        ChordQuality("aug", [0, 4, 8]), ChordQuality("sus4", [0, 5, 7]), ChordQuality("sus2", [0, 2, 7]),
        ChordQuality("7", [0, 4, 7, 10]), ChordQuality("maj7", [0, 4, 7, 11]), ChordQuality("m7", [0, 3, 7, 10]),
        ChordQuality("m7b5", [0, 3, 6, 10]), ChordQuality("dim7", [0, 3, 6, 9]), ChordQuality("6", [0, 4, 7, 9]),
        ChordQuality("m6", [0, 3, 7, 9]), ChordQuality("mMaj7", [0, 3, 7, 11]), ChordQuality("7sus4", [0, 5, 7, 10]),
        ChordQuality("add9", [0, 2, 4, 7]), ChordQuality("madd9", [0, 2, 3, 7]), ChordQuality("6/9", [0, 2, 4, 7, 9]),
        ChordQuality("9", [0, 2, 4, 7, 10]), ChordQuality("maj9", [0, 2, 4, 7, 11]), ChordQuality("m9", [0, 2, 3, 7, 10]),
        ChordQuality("m11", [0, 2, 3, 5, 7, 10]), ChordQuality("7b9", [0, 1, 4, 7, 10]), ChordQuality("7#9", [0, 3, 4, 7, 10]),
        ChordQuality("7#11", [0, 4, 6, 7, 10]), ChordQuality("13", [0, 2, 4, 7, 9, 10]), ChordQuality("maj7#11", [0, 4, 6, 7, 11]),
        ChordQuality("7#5", [0, 4, 8, 10]), ChordQuality("7b5", [0, 4, 6, 10]), ChordQuality("maj7#5", [0, 4, 8, 11]),
        ChordQuality("7b13", [0, 4, 7, 8, 10]), ChordQuality("7alt", [0, 1, 3, 4, 6, 8, 10]),
    ]
    public static let byName: [String: ChordQuality] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
    public static func named(_ name: String) -> ChordQuality { byName[name] ?? byName[""]! }

    public static let major = named(""), minor7 = named("m7"), dominant7 = named("7"), major7 = named("maj7")
}

public enum ChordFamily: String, Codable, Sendable { case major, minor, dominant, halfDiminished, diminished }

extension ChordQuality {
    public var family: ChordFamily {
        switch name {
        case "m7b5": return .halfDiminished
        case "dim", "dim7": return .diminished
        case "m", "m7", "m6", "m9", "m11", "madd9", "mMaj7": return .minor
        case "7", "9", "13", "7b9", "7#9", "7#11", "7b13", "7#5", "7b5", "7sus4", "7alt": return .dominant
        default: return .major
        }
    }
    public var isDominant: Bool { family == .dominant && !name.contains("sus") }
    public var isAltered: Bool { ["7b9", "7#9", "7#5", "7b5", "7b13", "7alt"].contains(name) }
    /// Display suffix ("" for a plain major triad, "–7" style is not used; charts read "m7").
    public var display: String { name }
}

/// A chord: root pitch class + quality (+ optional slash bass).
public struct Chord: Hashable, Codable, Sendable {
    public var root: PitchClass
    public var quality: ChordQuality
    public var bass: PitchClass?
    public init(root: PitchClass, quality: ChordQuality, bass: PitchClass? = nil) {
        self.root = mod12(root); self.quality = quality; self.bass = bass.map(mod12)
    }
    public init(_ root: PitchClass, _ qualityName: String) { self.init(root: root, quality: .named(qualityName)) }

    public var pitchClasses: [PitchClass] { quality.intervals.map { mod12(root + $0) } }
    public func transposed(by semis: Int) -> Chord {
        Chord(root: root + semis, quality: quality, bass: bass.map { $0 + semis })
    }
    public func symbol(flats: Bool) -> String {
        var s = pcName(root, flats: flats) + quality.display
        if let b = bass { s += "/" + pcName(b, flats: flats) }
        return s
    }
    public func symbolASCII(flats: Bool) -> String {
        var s = pcNameASCII(root, flats: flats) + quality.name
        if let b = bass { s += "/" + pcNameASCII(b, flats: flats) }
        return s
    }

    /// The four basic chord tones as intervals: root, a third, a fifth, a seventh (or sixth).
    public var basicToneIntervals: [Int] {
        let ivs = quality.intervals
        func first(_ c: [Int]) -> Int? { c.first { ivs.contains($0) } }
        var out = [0]
        if let t = first([4, 3, 5, 2]) { out.append(t) }
        if let f = first([7, 6, 8]) { out.append(f) }
        if let s = first([10, 11]) { out.append(s) } else if ivs.contains(9) { out.append(9) }
        return out
    }
    public var third: Int? { [4, 3, 5, 2].first { quality.intervals.contains($0) } }
    public var fifth: Int? { [7, 6, 8].first { quality.intervals.contains($0) } }
    public var seventh: Int? {
        if let s = [10, 11].first(where: { quality.intervals.contains($0) }) { return s }
        return quality.intervals.contains(9) ? 9 : nil
    }
    /// Guide tones: the 3rd and 7th (6th on sixth chords, the suspension on sus chords) as intervals.
    public var guideToneIntervals: [Int] {
        var out: [Int] = []
        if let t = third { out.append(t) }
        if let s = seventh { out.append(s) }
        return out
    }
}

// MARK: - Parsing chord symbols

public enum ChordSymbolParser {
    static let letterPC: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]

    /// Suffix aliases → canonical quality name. Lower-case keys are matched case-insensitively.
    static let aliases: [String: String] = [
        "": "", "maj": "", "major": "", "M": "", "Δ": "maj7", "^": "maj7", "^7": "maj7", "Δ7": "maj7",
        "m": "m", "min": "m", "minor": "m", "-": "m",
        "maj7": "maj7", "ma7": "maj7", "M7": "maj7", "Maj7": "maj7", "j7": "maj7",
        "m7": "m7", "min7": "m7", "-7": "m7", "mi7": "m7",
        "7": "7", "dom7": "7",
        "m7b5": "m7b5", "min7b5": "m7b5", "ø": "m7b5", "ø7": "m7b5", "-7b5": "m7b5", "h7": "m7b5", "h": "m7b5", "m7(b5)": "m7b5",
        "dim": "dim", "°": "dim", "o": "dim", "dim7": "dim7", "°7": "dim7", "o7": "dim7",
        "aug": "aug", "+": "aug", "+5": "aug", "#5": "aug",
        "sus": "sus4", "sus4": "sus4", "sus2": "sus2", "7sus4": "7sus4", "7sus": "7sus4", "9sus4": "7sus4", "9sus": "7sus4", "13sus": "7sus4",
        "6": "6", "maj6": "6", "M6": "6", "m6": "m6", "min6": "m6", "-6": "m6",
        "6/9": "6/9", "69": "6/9", "6add9": "6/9",
        "9": "9", "maj9": "maj9", "M9": "maj9", "^9": "maj9", "m9": "m9", "min9": "m9", "-9": "m9",
        "add9": "add9", "add2": "add9", "madd9": "madd9", "m11": "m11", "min11": "m11", "-11": "m11", "11": "m11",
        "13": "13", "7b9": "7b9", "7#9": "7#9", "7#11": "7#11", "7b13": "7b13",
        "7#5": "7#5", "7+5": "7#5", "7+": "7#5", "7b5": "7b5", "7alt": "7alt", "alt": "7alt",
        "maj7#11": "maj7#11", "^7#11": "maj7#11", "maj7#5": "maj7#5", "^7#5": "maj7#5",
        "mMaj7": "mMaj7", "mM7": "mMaj7", "minMaj7": "mMaj7", "mmaj7": "mMaj7", "-^7": "mMaj7", "m^7": "mMaj7",
    ]

    /// Parse "F#m7(b5)/C#", "Bbmaj7", "D-7", "Gø", "C△7" … Returns nil if it isn't a chord symbol.
    public static func parse(_ raw: String) -> Chord? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        s = s.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b")
             .replacingOccurrences(of: "△", with: "Δ")
        guard let first = s.first, let base = letterPC[Character(first.uppercased())] else { return nil }
        var rest = String(s.dropFirst())
        var root = base
        if rest.hasPrefix("#") { root += 1; rest.removeFirst() }
        else if rest.hasPrefix("b") && !rest.hasPrefix("b5") && !rest.hasPrefix("b9") && !rest.hasPrefix("b13") { root -= 1; rest.removeFirst() }
        var bass: PitchClass? = nil
        if rest != "6/9", let slash = rest.lastIndex(of: "/") {
            let bassStr = String(rest[rest.index(after: slash)...])
            if let bl = bassStr.first, let bpc = letterPC[Character(bl.uppercased())] {
                var b = bpc
                let acc = bassStr.dropFirst()
                if acc == "#" { b += 1 } else if acc == "b" { b -= 1 }
                bass = mod12(b)
                rest = String(rest[..<slash])
            }
        }
        rest = rest.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        let qname: String
        if let q = aliases[rest] { qname = q }
        else if let q = aliases[rest.lowercased()] { qname = q }
        else if rest.hasPrefix("maj"), let q = aliases["maj" + rest.dropFirst(3)] { qname = q }
        else { qname = guessQuality(rest) }
        return Chord(root: root, quality: .named(qname), bass: bass)
    }

    /// Loose fallback for suffixes with extra tensions we don't model ("7b9#11", "m7add11"…).
    static func guessQuality(_ rest: String) -> String {
        let r = rest.lowercased()
        if r.hasPrefix("m7b5") || r.hasPrefix("ø") || r.hasPrefix("h") { return "m7b5" }
        if r.hasPrefix("dim7") || r.hasPrefix("o7") { return "dim7" }
        if r.hasPrefix("dim") || r.hasPrefix("o") { return "dim" }
        if r.hasPrefix("maj") || r.hasPrefix("^") || r.hasPrefix("δ") { return "maj7" }
        if r.hasPrefix("m") || r.hasPrefix("-") || r.hasPrefix("min") {
            if r.contains("maj7") || r.contains("^7") { return "mMaj7" }
            return r.contains("6") && !r.contains("7") ? "m6" : "m7"
        }
        if r.contains("sus") { return r.contains("7") || r.contains("9") || r.contains("13") ? "7sus4" : "sus4" }
        if r.hasPrefix("7") || r.hasPrefix("9") || r.hasPrefix("13") || r.hasPrefix("11") {
            if r.contains("alt") { return "7alt" }
            if r.contains("b9") { return "7b9" }
            if r.contains("#9") { return "7#9" }
            if r.contains("#11") { return "7#11" }
            if r.contains("b13") { return "7b13" }
            if r.contains("#5") || r.contains("+") { return "7#5" }
            if r.contains("b5") { return "7b5" }
            return r.hasPrefix("13") ? "13" : r.hasPrefix("9") ? "9" : "7"
        }
        if r.hasPrefix("6") { return r.contains("9") ? "6/9" : "6" }
        return ""
    }

    /// Parse free text: bars (|), commas, repeat marks (%) ignored.
    public static func parseProgression(_ text: String) -> [Chord] {
        let seps = CharacterSet(charactersIn: " \t\n|,·")
        return text.components(separatedBy: seps).compactMap { tok in
            let t = tok.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t == "%" || t == "/" || t == "-" || t == ":" { return nil }
            return parse(t)
        }
    }
}

// MARK: - Function in a key

public enum RomanNumeral {
    static let majorDiatonic: [Int: String] = [0: "I", 2: "ii", 4: "iii", 5: "IV", 7: "V", 9: "vi", 11: "vii"]
    static let minorDiatonic: [Int: String] = [0: "i", 2: "ii", 3: "III", 5: "iv", 7: "V", 8: "VI", 10: "VII"]
    static let degreeNames = ["I", "♭II", "II", "♭III", "III", "IV", "♭V", "V", "♭VI", "VI", "♭VII", "VII"]

    /// A functional label for `chord` in `key`: "ii7", "V7", "V7/ii", "subV7", "bVII7" …
    public static func label(_ chord: Chord, in key: Key) -> String {
        let deg = mod12(chord.root - key.tonic)
        let fam = chord.quality.family
        let suffix = chord.quality.name
        // secondary dominants: a dominant a fifth above a diatonic degree
        if chord.quality.isDominant && deg != 7 {
            let target = mod12(deg - 7)
            let table = key.mode == .minor ? minorDiatonic : majorDiatonic
            if let t = table[target], target != 0 { return "V7/" + t }
            if deg == 1 { return "subV7" }
        }
        var base = degreeNames[deg]
        let isMinorish = fam == .minor || fam == .halfDiminished || fam == .diminished
        if isMinorish { base = base.lowercased() }
        if fam == .halfDiminished { return base + "ø7" }
        if fam == .diminished { return base + "°" + (suffix == "dim7" ? "7" : "") }
        return base + suffix
    }

    /// Scale-degree number ("1", "♭3", "♯4" …) of a pitch class in a key.
    public static func degree(of pc: PitchClass, in key: Key) -> String {
        let names = ["1", "♭2", "2", "♭3", "3", "4", "♯4", "5", "♭6", "6", "♭7", "7"]
        return names[mod12(pc - key.tonic)]
    }
}

/// Guess a key from a chord sequence (Krumhansl-ish profile over chord tones, weighted
/// toward the first and last chords).
public func guessKey(from chords: [Chord]) -> Key? {
    guard !chords.isEmpty else { return nil }
    let majorProfile: [Double] = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    let minorProfile: [Double] = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
    var hist = [Double](repeating: 0, count: 12)
    for (i, c) in chords.enumerated() {
        let w: Double = (i == 0 || i == chords.count - 1) ? 2 : 1
        for (j, pc) in c.pitchClasses.enumerated() { hist[pc] += w * (j == 0 ? 1.5 : 1) }
    }
    var best: (Key, Double)? = nil
    for tonic in 0..<12 {
        for mode in Mode.allCases {
            let prof = mode == .major ? majorProfile : minorProfile
            var score = 0.0
            for pc in 0..<12 { score += hist[pc] * prof[mod12(pc - tonic)] }
            // the final chord being the tonic is strong evidence
            if let last = chords.last, last.root == tonic {
                let lastMinor = last.quality.family == .minor
                if (mode == .minor) == lastMinor { score *= 1.25 }
            }
            if best == nil || score > best!.1 { best = (Key(tonic: tonic, mode: mode), score) }
        }
    }
    return best?.0
}
