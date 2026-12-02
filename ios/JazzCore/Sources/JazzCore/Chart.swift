// Chart.swift — a lead sheet's changes: bars of chords, sections, key, meter,
// style and tempo; flattening to a timeline; transposition; the built-in
// exercises and a starter library of common-practice changes (chord
// progressions are not copyrightable; no copyrighted melodies ship).

import Foundation

public enum CompStyle: String, Codable, CaseIterable, Sendable {
    case swing, bossa, ballad, waltz, latin, straight
    public var label: String { rawValue }
}

/// One chord occupying part of a bar.
public struct BarChord: Hashable, Codable, Sendable {
    public var chord: Chord
    public var beat: Double       // offset inside the bar, in beats
    public var duration: Double   // in beats
    public init(chord: Chord, beat: Double, duration: Double) { self.chord = chord; self.beat = beat; self.duration = duration }
}

public struct Bar: Hashable, Codable, Sendable {
    public var chords: [BarChord]
    public var sectionLabel: String?     // "A", "B", "bridge" — set on the first bar of a section
    public var endsSection: Bool
    public init(chords: [BarChord], sectionLabel: String? = nil, endsSection: Bool = false) {
        self.chords = chords; self.sectionLabel = sectionLabel; self.endsSection = endsSection
    }
}

public struct Section: Hashable, Codable, Sendable {
    public var name: String
    public var bars: [String]          // each bar is "Dm7 G7" — chords split the bar evenly
    public init(_ name: String, _ bars: [String]) { self.name = name; self.bars = bars }
}

/// A chart in its authored form (strings), plus the derived bars.
public struct Chart: Hashable, Codable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var composer: String
    public var key: Key
    public var beatsPerBar: Int
    public var style: CompStyle
    public var tempo: Int
    public var sections: [Section]
    public var source: String            // "exercise", "library", "iReal Pro", "MusicXML", "paste"

    public init(id: String, title: String, composer: String = "", key: Key, beatsPerBar: Int = 4,
                style: CompStyle = .swing, tempo: Int = 120, sections: [Section], source: String = "library") {
        self.id = id; self.title = title; self.composer = composer; self.key = key
        self.beatsPerBar = beatsPerBar; self.style = style; self.tempo = tempo
        self.sections = sections; self.source = source
    }

    /// Bars with chords placed on beats. Unparseable tokens are skipped; a bar
    /// with no parseable chord repeats the previous chord.
    public var bars: [Bar] {
        var out: [Bar] = []
        var prev: Chord? = nil
        for sec in sections {
            for (i, barStr) in sec.bars.enumerated() {
                let toks = barStr.split(whereSeparator: { $0 == " " }).map(String.init)
                var chords: [Chord] = toks.compactMap { tok in
                    if tok == "%" || tok == "/" { return prev }
                    return ChordSymbolParser.parse(tok)
                }
                if chords.isEmpty, let p = prev { chords = [p] }
                let dur = Double(beatsPerBar) / Double(max(1, chords.count))
                let placed = chords.enumerated().map { j, c in BarChord(chord: c, beat: Double(j) * dur, duration: dur) }
                prev = chords.last ?? prev
                out.append(Bar(chords: placed, sectionLabel: i == 0 ? sec.name : nil, endsSection: i == sec.bars.count - 1))
            }
        }
        return out
    }

    public var barCount: Int { sections.reduce(0) { $0 + $1.bars.count } }
    public var totalBeats: Double { Double(barCount * beatsPerBar) }

    /// The chords laid on an absolute beat timeline.
    public struct TimelineChord: Hashable, Sendable {
        public var index: Int
        public var bar: Int
        public var startBeat: Double
        public var duration: Double
        public var chord: Chord
    }
    public var timeline: [TimelineChord] {
        var out: [TimelineChord] = []
        for (bi, bar) in bars.enumerated() {
            for bc in bar.chords {
                out.append(TimelineChord(index: out.count, bar: bi, startBeat: Double(bi * beatsPerBar) + bc.beat,
                                         duration: bc.duration, chord: bc.chord))
            }
        }
        return out
    }

    /// Bar ranges of each section: (name, firstBar, lastBar).
    public var sectionRanges: [(name: String, first: Int, last: Int)] {
        var out: [(String, Int, Int)] = []
        var start = 0
        for sec in sections {
            out.append((sec.name, start, start + sec.bars.count - 1))
            start += sec.bars.count
        }
        return out
    }

    /// Transpose every chord (and the key). Chart strings are rewritten with the new key's spelling.
    public func transposed(by semis: Int) -> Chart {
        let newKey = key.transposed(by: semis)
        let flats = newKey.usesFlats
        var c = self
        c.key = newKey
        c.sections = sections.map { sec in
            Section(sec.name, sec.bars.map { barStr in
                barStr.split(separator: " ").map { tok in
                    if let ch = ChordSymbolParser.parse(String(tok)) { return ch.transposed(by: semis).symbolASCII(flats: flats) }
                    return String(tok)
                }.joined(separator: " ")
            })
        }
        return c
    }

    /// Transpose so the tonic lands on `tonic`.
    public func inKey(_ tonic: PitchClass) -> Chart { transposed(by: mod12(tonic - key.tonic)) }

    /// A chart from pasted text: bars split on "|" or newlines.
    public static func fromText(_ text: String, title: String = "pasted changes") -> Chart? {
        let barStrs: [String] = text.split(whereSeparator: { $0 == "|" || $0 == "\n" }).compactMap { piece in
            let toks = ChordSymbolParser.parseProgression(String(piece))
            if toks.isEmpty { return nil }
            return toks.map { $0.symbolASCII(flats: true) }.joined(separator: " ")
        }
        guard !barStrs.isEmpty else { return nil }
        let chords = barStrs.flatMap { ChordSymbolParser.parseProgression($0) }
        let key = guessKey(from: chords) ?? Key(tonic: chords[0].root)
        return Chart(id: "paste-\(UUID().uuidString.prefix(8))", title: title, key: key, sections: [Section("", barStrs)], source: "paste")
    }
}

// MARK: - Exercises and a starter library

public enum ChartLibrary {
    /// ii–V–I around the cycle of fourths, two bars per key.
    static func cycle251Bars() -> [String] {
        var bars: [String] = []
        for tonic in cycleOfFourths {
            let f = Key(tonic: tonic).usesFlats
            bars.append("\(pcNameASCII(tonic + 2, flats: f))m7 \(pcNameASCII(tonic + 7, flats: f))7")
            bars.append("\(pcNameASCII(tonic, flats: f))maj7")
        }
        return bars
    }

    public static let exercises: [Chart] = [
        Chart(id: "ex-251", title: "ii–V–I · one key, a bar each", key: Key(tonic: 0), tempo: 96,
              sections: [Section("", ["Dm7", "G7", "Cmaj7", "Cmaj7"])], source: "exercise"),
        Chart(id: "ex-251-fast", title: "ii–V–I · one key, two beats each", key: Key(tonic: 0), tempo: 120,
              sections: [Section("", ["Dm7 G7", "Cmaj7", "Dm7 G7", "Cmaj7"])], source: "exercise"),
        Chart(id: "ex-m251", title: "minor ii–V–i · one key", key: Key(tonic: 0, mode: .minor), tempo: 96,
              sections: [Section("", ["Dm7b5", "G7b9", "Cm7", "Cm7"])], source: "exercise"),
        Chart(id: "ex-251-cycle", title: "ii–V–I · around the cycle, 12 keys", key: Key(tonic: 0), tempo: 110,
              sections: [Section("", cycle251Bars())], source: "exercise"),
        Chart(id: "ex-turnaround", title: "I–vi–ii–V turnaround", key: Key(tonic: 0), tempo: 104,
              sections: [Section("", ["Cmaj7", "Am7", "Dm7", "G7"])], source: "exercise"),
        Chart(id: "ex-vamp", title: "one-chord vamp · Dm7 (digital patterns)", key: Key(tonic: 0), tempo: 100,
              sections: [Section("", ["Dm7", "Dm7", "Dm7", "Dm7"])], source: "exercise"),
        Chart(id: "ex-blues-f", title: "jazz blues in F", key: Key(tonic: 5), tempo: 120,
              sections: [Section("", ["F7", "Bb7", "F7", "Cm7 F7", "Bb7", "Bdim7", "F7", "Am7 D7", "Gm7", "C7", "F7 D7", "Gm7 C7"])], source: "exercise"),
        Chart(id: "ex-blues-basic", title: "12-bar blues in F · basic (Tune 1 if you have none)", key: Key(tonic: 5), tempo: 100,
              sections: [Section("", ["F7", "Bb7", "F7", "F7", "Bb7", "Bb7", "F7", "F7", "C7", "Bb7", "F7", "C7"])], source: "exercise"),
        Chart(id: "ex-rhythm-a", title: "rhythm changes · A section", key: Key(tonic: 10), tempo: 150,
              sections: [Section("A", ["Bbmaj7 G7", "Cm7 F7", "Dm7 G7", "Cm7 F7", "Fm7 Bb7", "Ebmaj7 Edim7", "Dm7 G7", "Cm7 F7"])], source: "exercise"),
    ]

    /// Common-practice changes for a few standards (chords only).
    public static let standards: [Chart] = [
        Chart(id: "autumn-leaves", title: "Autumn Leaves", composer: "Kosma", key: Key(tonic: 7, mode: .minor), tempo: 120, sections: [
            Section("A", ["Cm7", "F7", "Bbmaj7", "Ebmaj7", "Am7b5", "D7", "Gm6", "Gm6"]),
            Section("A", ["Cm7", "F7", "Bbmaj7", "Ebmaj7", "Am7b5", "D7", "Gm6", "Gm6"]),
            Section("B", ["Am7b5", "D7", "Gm6", "Gm6", "Cm7", "F7", "Bbmaj7", "Ebmaj7"]),
            Section("C", ["Am7b5", "D7", "Gm7 Gb7", "Fm7 E7", "Am7b5", "D7", "Gm6", "Gm6"]),
        ]),
        Chart(id: "all-the-things", title: "All the Things You Are", composer: "Kern", key: Key(tonic: 8), tempo: 132, sections: [
            Section("A", ["Fm7", "Bbm7", "Eb7", "Abmaj7", "Dbmaj7", "G7", "Cmaj7", "Cmaj7"]),
            Section("A", ["Cm7", "Fm7", "Bb7", "Ebmaj7", "Abmaj7", "D7", "Gmaj7", "Gmaj7"]),
            Section("B", ["Am7", "D7", "Gmaj7", "Gmaj7", "F#m7b5", "B7", "Emaj7", "C7#5"]),
            Section("A", ["Fm7", "Bbm7", "Eb7", "Abmaj7", "Dbmaj7", "Dbm7", "Cm7", "Bdim7", "Bbm7", "Eb7", "Abmaj7", "Gm7b5 C7"]),
        ]),
        Chart(id: "blue-bossa", title: "Blue Bossa", composer: "Dorham", key: Key(tonic: 0, mode: .minor), style: .bossa, tempo: 140, sections: [
            Section("A", ["Cm7", "Cm7", "Fm7", "Fm7", "Dm7b5", "G7b9", "Cm7", "Cm7"]),
            Section("B", ["Ebm7", "Ab7", "Dbmaj7", "Dbmaj7", "Dm7b5", "G7b9", "Cm7", "Dm7b5 G7b9"]),
        ]),
        Chart(id: "take-the-a-train", title: "Take the A Train", composer: "Strayhorn", key: Key(tonic: 0), tempo: 160, sections: [
            Section("A", ["Cmaj7", "Cmaj7", "D7#11", "D7#11", "Dm7", "G7", "Cmaj7", "Dm7 G7"]),
            Section("A", ["Cmaj7", "Cmaj7", "D7#11", "D7#11", "Dm7", "G7", "Cmaj7", "Cmaj7"]),
            Section("B", ["Fmaj7", "Fmaj7", "Fmaj7", "Fmaj7", "D7", "D7", "Dm7", "G7"]),
            Section("A", ["Cmaj7", "Cmaj7", "D7#11", "D7#11", "Dm7", "G7", "Cmaj7", "Dm7 G7"]),
        ]),
        Chart(id: "there-will-never-be", title: "There Will Never Be Another You", composer: "Warren", key: Key(tonic: 3), tempo: 150, sections: [
            Section("A", ["Ebmaj7", "Ebmaj7", "Dm7b5", "G7", "Cm7", "Cm7", "Bbm7", "Eb7"]),
            Section("B", ["Abmaj7", "Db7", "Ebmaj7", "Cm7", "Fm7", "Bb7", "Gm7 C7", "Fm7 Bb7"]),
            Section("A", ["Ebmaj7", "Ebmaj7", "Dm7b5", "G7", "Cm7", "Cm7", "Bbm7", "Eb7"]),
            Section("C", ["Abmaj7", "Db7", "Ebmaj7", "Am7 D7", "Ebmaj7 Ab7", "Gm7 C7", "Fm7 Bb7", "Ebmaj7 Fm7 Bb7"]),
        ]),
        Chart(id: "tune-up", title: "Tune Up", composer: "Davis", key: Key(tonic: 2), tempo: 180, sections: [
            Section("A", ["Em7", "A7", "Dmaj7", "Dmaj7", "Dm7", "G7", "Cmaj7", "Cmaj7"]),
            Section("B", ["Cm7", "F7", "Bbmaj7", "Bbmaj7", "Em7", "F7", "Bbmaj7", "A7"]),
        ]),
        Chart(id: "solar", title: "Solar", composer: "Davis", key: Key(tonic: 0, mode: .minor), tempo: 160, sections: [
            Section("A", ["Cm6", "Cm6", "Gm7", "C7", "Fmaj7", "Fmaj7", "Fm7", "Bb7", "Ebmaj7", "Ebm7 Ab7", "Dbmaj7", "Dm7b5 G7b9"]),
        ]),
        Chart(id: "summertime", title: "Summertime", composer: "Gershwin", key: Key(tonic: 9, mode: .minor), style: .ballad, tempo: 80, sections: [
            Section("A", ["Am6", "Bm7b5 E7", "Am6", "Bm7b5 E7", "Am6", "Dm7", "F7", "E7"]),
            Section("B", ["Am6", "Bm7b5 E7", "Am6", "Bm7b5 E7", "Cmaj7", "F7", "Am6 E7", "Am6"]),
        ]),
        Chart(id: "someday-my-prince", title: "Someday My Prince Will Come", composer: "Churchill", key: Key(tonic: 10), beatsPerBar: 3, style: .waltz, tempo: 144, sections: [
            Section("A", ["Bbmaj7", "D7#5", "Ebmaj7", "G7", "Cm7", "G7#5", "Cm7", "F7"]),
            Section("B", ["Dm7", "G7", "Cm7", "F7", "Dm7", "Db7", "Cm7", "F7"]),
            Section("A", ["Bbmaj7", "D7#5", "Ebmaj7", "G7", "Cm7", "G7#5", "Cm7", "F7"]),
            Section("C", ["Dm7", "Dbdim7", "Cm7", "F7", "Bbmaj7", "Ebmaj7", "Bbmaj7", "F7"]),
        ]),
    ]

    public static var all: [Chart] { exercises + standards }
    public static func chart(id: String) -> Chart? { all.first { $0.id == id } }
}
