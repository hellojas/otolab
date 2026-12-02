// Accompaniment.swift — the generated band as pure data: for a chart at a
// tempo it emits timed events (bass notes, comp hits, clicks) the app's synth
// renders. This is the "generated" source in JPR-18; a recorded band would be
// a different renderer, labelled as such. Swing places offbeat eighths on the
// back of the triplet.

import Foundation

public enum CompVoice: String, Codable, Sendable { case bass, comp, click, melody }

public struct CompEvent: Hashable, Codable, Sendable {
    public var beat: Double          // absolute beat from the top of the form (count-in is negative)
    public var voice: CompVoice
    public var midi: [Int]           // one note for bass/click, several for a comp hit
    public var duration: Double      // beats
    public var velocity: Double      // 0–1
    public var accent: Bool
    public init(beat: Double, voice: CompVoice, midi: [Int], duration: Double, velocity: Double, accent: Bool = false) {
        self.beat = beat; self.voice = voice; self.midi = midi; self.duration = duration; self.velocity = velocity; self.accent = accent
    }
}

public enum Accompaniment {
    /// A comp voicing (no low root — the bass covers it): 3rd, 5th, 7th, 9th-ish around C4.
    public static func compVoicing(_ chord: Chord) -> [Int] {
        let ivs = chord.quality.intervals.filter { $0 != 0 }
        let base = 60 + mod12(chord.root)
        var notes = ivs.map { base + $0 }
        while let mx = notes.max(), mx > 79 { notes = notes.map { $0 == mx ? $0 - 12 : $0 } }
        return Array(Set(notes)).sorted().prefix(4).map { $0 }
    }

    static func bassRoot(_ chord: Chord) -> Int {
        var b = 36 + (chord.bass ?? chord.root)
        if b > 43 { b -= 12 }
        return b
    }

    /// Events for one chord occupying `len` beats starting at `start`.
    static func comp(_ chord: Chord, start s: Double, len: Double, style: CompStyle, next: Chord?, into events: inout [CompEvent]) {
        let voicing = compVoicing(chord)
        let b = bassRoot(chord)
        let fifth = b + (chord.fifth ?? 7)
        func bass(_ t: Double, _ m: Int, _ d: Double = 0.95, _ v: Double = 0.6) { events.append(CompEvent(beat: t, voice: .bass, midi: [m], duration: d, velocity: v)) }
        func hit(_ t: Double, _ d: Double, _ v: Double = 0.35) { events.append(CompEvent(beat: t, voice: .comp, midi: voicing, duration: d, velocity: v)) }

        switch style {
        case .ballad:
            bass(s, b, len); hit(s, len * 0.95, 0.3)
            if len >= 4 { hit(s + 2, 1.8, 0.22) }
        case .waltz:
            bass(s, b, 1.2); hit(s + 1, 0.8, 0.28); hit(s + 2, 0.8, 0.26)
        case .bossa, .latin:
            if len >= 4 {
                bass(s, b, 1.4); bass(s + 1.5, fifth, 0.45, 0.5); bass(s + 2, b, 1.4); bass(s + 3.5, fifth, 0.45, 0.5)
                hit(s, 0.6, 0.28); hit(s + 1.5, 0.9, 0.32); hit(s + 3, 0.9, 0.28)
            } else {
                bass(s, b, 1.4); bass(s + 1.5, fifth, 0.45, 0.5); hit(s + 0.5, 1.1, 0.32)
            }
        case .straight:
            for k in 0..<Int(len.rounded(.down)) { bass(s + Double(k), k % 2 == 0 ? b : fifth, 0.9, 0.55) }
            hit(s, 0.9, 0.3); if len >= 4 { hit(s + 2, 0.9, 0.3) }
        case .swing:
            // walking-ish: root, 3rd/5th, 5th, approach into the next root
            let n = Int(len.rounded(.down))
            let line = TargetEngine.walkingBass(chord, beats: len, next: next)
            if n >= 1 {
                for (k, t) in line.enumerated() where k < n { bass(s + Double(k), t.midi, 0.9, k == 0 ? 0.62 : 0.52) }
            }
            if len >= 4 { hit(s + 1, 1.3, 0.32); hit(s + 2.5, 1.0, 0.26) }
            else if len >= 2 { hit(s + 0.5, 1.2, 0.32) }
            else { hit(s, 0.8, 0.3) }
        }
    }

    /// Build the band for a whole form. `countIn` adds a bar of clicks before beat 0.
    public static func events(for chart: Chart, style: CompStyle? = nil, countIn: Bool = true, bars range: ClosedRange<Int>? = nil) -> [CompEvent] {
        var out: [CompEvent] = []
        let st = style ?? chart.style
        let tl = chart.timeline
        let bpb = Double(chart.beatsPerBar)
        if countIn {
            for i in 0..<chart.beatsPerBar {
                out.append(CompEvent(beat: -bpb + Double(i), voice: .click, midi: [i == 0 ? 76 : 72], duration: 0.1, velocity: i == 0 ? 0.9 : 0.6, accent: i == 0))
            }
        }
        for (i, tc) in tl.enumerated() {
            if let r = range, !r.contains(tc.bar) { continue }
            let next = tl[(i + 1) % tl.count].chord
            comp(tc.chord, start: tc.startBeat, len: tc.duration, style: st, next: next, into: &out)
        }
        return out.sorted { $0.beat < $1.beat }
    }

    /// Swing: offbeat eighths land on the back of the triplet.
    public static func swung(_ beat: Double, style: CompStyle) -> Double {
        guard style == .swing else { return beat }
        let frac = beat - beat.rounded(.down)
        return abs(frac - 0.5) < 0.01 ? beat + 1.0 / 6.0 : beat
    }

    /// Audition a concept's targets over one chord as a short line (beats relative to 0).
    public static func auditionEvents(chord: Chord, targets: [Target], beats: Double, isBass: Bool) -> [CompEvent] {
        var out: [CompEvent] = []
        let len = max(beats, Double(targets.count) * 0.5 + 0.5)
        if !isBass { out.append(CompEvent(beat: 0, voice: .bass, midi: [bassRoot(chord)], duration: len, velocity: 0.45)) }
        out.append(CompEvent(beat: 0, voice: .comp, midi: compVoicing(chord), duration: len, velocity: 0.22))
        let step: Double = isBass ? 1 : (targets.count > 4 ? 0.5 : 0.75)
        for (i, t) in targets.enumerated() {
            out.append(CompEvent(beat: t.beat ?? Double(i) * step, voice: .melody, midi: [t.midi], duration: step * 0.9, velocity: 0.85))
        }
        return out
    }
}
