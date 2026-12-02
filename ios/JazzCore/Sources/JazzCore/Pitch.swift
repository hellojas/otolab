// Pitch.swift — pitch classes, spelling, keys and transposition.

import Foundation

/// A pitch class 0–11 (C = 0).
public typealias PitchClass = Int

@inlinable public func mod12(_ x: Int) -> Int { ((x % 12) + 12) % 12 }

public enum NoteNames {
    public static let sharp = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    public static let flat  = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    /// ASCII spellings, for chart text and file export.
    public static let sharpASCII = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    public static let flatASCII  = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
}

public enum Mode: String, Codable, CaseIterable, Sendable {
    case major, minor
}

/// A key: tonic pitch class + mode.
public struct Key: Hashable, Codable, Sendable {
    public var tonic: PitchClass
    public var mode: Mode
    public init(tonic: PitchClass, mode: Mode = .major) { self.tonic = mod12(tonic); self.mode = mode }

    static let flatMajorTonics: Set<Int> = [5, 10, 3, 8, 1, 6]      // F B♭ E♭ A♭ D♭ G♭
    static let flatMinorTonics: Set<Int> = [2, 7, 0, 5, 10, 3]      // Dm Gm Cm Fm B♭m E♭m

    /// Whether this key spells its notes with flats.
    public var usesFlats: Bool {
        mode == .minor ? Key.flatMinorTonics.contains(tonic) : Key.flatMajorTonics.contains(tonic)
    }
    public var name: String { pcName(tonic, flats: usesFlats) + (mode == .minor ? "m" : "") }

    public func transposed(by semitones: Int) -> Key { Key(tonic: tonic + semitones, mode: mode) }

    /// The relative major of a minor key (or self).
    public var relativeMajor: Key { mode == .minor ? Key(tonic: tonic + 3) : self }
}

public func pcName(_ pc: PitchClass, flats: Bool) -> String {
    (flats ? NoteNames.flat : NoteNames.sharp)[mod12(pc)]
}
public func pcNameASCII(_ pc: PitchClass, flats: Bool) -> String {
    (flats ? NoteNames.flatASCII : NoteNames.sharpASCII)[mod12(pc)]
}
/// "F♯4"-style name for a MIDI note.
public func midiName(_ midi: Int, flats: Bool) -> String {
    pcName(mod12(midi), flats: flats) + String(midi / 12 - 1)
}

/// The cycle of fourths starting on C: C F B♭ E♭ A♭ D♭ G♭ B E A D G.
public let cycleOfFourths: [PitchClass] = (0..<12).map { mod12($0 * 5) }

/// Chromatic order starting on C.
public let chromaticKeys: [PitchClass] = Array(0..<12)

/// Transposing instruments: how written pitch relates to concert pitch.
public enum Transposition: String, Codable, CaseIterable, Sendable {
    case concert        // piano, guitar, voice, flute
    case bFlat          // tenor, soprano, trumpet, clarinet
    case eFlat          // alto, bari
    case bassClef8vb    // double bass, bass guitar (sounds an octave lower than written)

    /// Semitones to ADD to a concert pitch class to get the written one.
    public var writtenShift: Int {
        switch self {
        case .concert, .bassClef8vb: return 0
        case .bFlat: return 2
        case .eFlat: return 9
        }
    }
    public var label: String {
        switch self {
        case .concert: return "C · concert"
        case .bFlat: return "B♭"
        case .eFlat: return "E♭"
        case .bassClef8vb: return "bass · 8vb"
        }
    }
}

/// Nearest MIDI with pitch class `pc` to `ref` (ties go down).
public func nearestMidi(_ pc: PitchClass, to ref: Int) -> Int {
    var m = ref + mod12(pc - ref)
    if m - ref > 6 { m -= 12 }
    return m
}
/// Lowest MIDI ≥ `lo` with pitch class `pc`.
public func placeAbove(_ pc: PitchClass, _ lo: Int) -> Int { lo + mod12(pc - lo) }
/// Fold a MIDI note into [lo, hi] by octaves.
public func clampOctaves(_ m: Int, _ lo: Int, _ hi: Int) -> Int {
    var x = m
    while x < lo { x += 12 }
    while x > hi { x -= 12 }
    return x
}

public func midiToFrequency(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
public func frequencyToMidi(_ f: Double) -> Double { 69 + 12 * log2(f / 440) }
