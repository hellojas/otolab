// PitchDetector.swift — monophonic pitch detection (McLeod / NSDF) with an
// octave-error guard, plus the note-onset gate that decides when a sung or
// played note "counts" (in tune within a tolerance and held a moment, so a
// slid-through note does not). Hears ONE note at a time — voice, sax, one
// piano hand with the pedal up. Pure Swift; the app feeds it Float frames.

import Foundation

public struct PitchReading: Sendable {
    public var frequency: Double
    public var midi: Int
    public var cents: Int          // deviation from `midi`, −50…+50
    public var clarity: Double     // NSDF peak height 0–1
    public var midiFloat: Double { Double(midi) + Double(cents) / 100 }
}

/// Instrument kind sets the analysis window and range (a bass at 41 Hz needs a
/// window ~3× longer than a voice).
public enum InputKind: String, Codable, CaseIterable, Sendable {
    case voice, sax, pianoOneHand, trumpet, guitar, bass

    public var minFrequency: Double {
        switch self { case .bass: return 38; case .guitar: return 75; default: return 70 }
    }
    public var maxFrequency: Double {
        switch self { case .bass: return 400; case .voice: return 1100; default: return 1400 }
    }
    /// Analysis window in samples at 44.1/48 kHz.
    public var windowSize: Int { self == .bass ? 4096 : 2048 }
    /// Pitch tolerance in cents for a note to count (voice is less precise than a key or a reed).
    public var defaultToleranceCents: Int {
        switch self { case .voice: return 50; case .pianoOneHand, .guitar: return 30; default: return 35 }
    }
    public var label: String {
        switch self {
        case .voice: return "voice"; case .sax: return "sax"; case .pianoOneHand: return "piano · one hand, pedal up"
        case .trumpet: return "trumpet"; case .guitar: return "guitar"; case .bass: return "bass"
        }
    }
}

public struct PitchDetector: Sendable {
    public var kind: InputKind
    public var clarityThreshold: Double = 0.9
    public var silenceRMS: Double = 0.01

    public init(kind: InputKind = .voice) { self.kind = kind }

    /// Detect the pitch in one frame of mono samples. Returns nil when the frame
    /// is too quiet or too noisy to trust.
    public func detect(_ samples: [Float], sampleRate: Double) -> PitchReading? {
        let n = samples.count
        guard n > 64 else { return nil }
        var rms: Double = 0
        for s in samples { rms += Double(s * s) }
        rms = (rms / Double(n)).squareRoot()
        if rms < silenceRMS { return nil }

        let maxLag = min(n - 2, Int(sampleRate / kind.minFrequency))
        let minLag = max(2, Int(sampleRate / kind.maxFrequency))
        guard maxLag > minLag else { return nil }
        var nsdf = [Double](repeating: 0, count: maxLag + 2)
        for lag in minLag...maxLag {
            var acf = 0.0, div = 0.0
            var i = 0
            while i < n - lag {
                let a = Double(samples[i]), b = Double(samples[i + lag])
                acf += a * b; div += a * a + b * b
                i += 1
            }
            nsdf[lag] = div > 0 ? 2 * acf / div : 0
        }
        // first key maximum: skip the lag-0 shoulder, then take the highest peak
        var lag = minLag
        while lag <= maxLag && nsdf[lag] > 0 { lag += 1 }
        var bestLag = -1, bestVal = 0.0
        while lag < maxLag {
            if nsdf[lag] > 0 && nsdf[lag] > nsdf[lag - 1] && nsdf[lag] >= nsdf[lag + 1] {
                if nsdf[lag] > bestVal { bestVal = nsdf[lag]; bestLag = lag }
                while lag < maxLag && nsdf[lag + 1] <= nsdf[lag] { lag += 1 }
                if bestVal > 0.95 { break }
            }
            lag += 1
        }
        guard bestLag > 0, bestVal >= clarityThreshold else { return nil }
        // octave-error guard: if a peak at half / third the period is nearly as strong, prefer it
        var chosen = bestLag
        for div in [2, 3, 4] {
            let l = bestLag / div
            if l >= minLag, l > 1, nsdf[l] > bestVal * 0.92, nsdf[l] > nsdf[l - 1], nsdf[l] >= nsdf[l + 1] { chosen = l; break }
        }
        let a = nsdf[chosen - 1], b = nsdf[chosen], c = nsdf[chosen + 1]
        let denom = a - 2 * b + c
        let shift = denom != 0 ? 0.5 * (a - c) / denom : 0
        let freq = sampleRate / (Double(chosen) + shift)
        guard freq >= kind.minFrequency, freq <= kind.maxFrequency else { return nil }
        let mf = frequencyToMidi(freq)
        let midi = Int(mf.rounded())
        return PitchReading(frequency: freq, midi: midi, cents: Int(((mf - Double(midi)) * 100).rounded()), clarity: bestVal)
    }
}

/// Turns a stream of readings into note onsets: a note counts once it has
/// held within tolerance for `holdFrames` consecutive frames; a new onset needs
/// a different pitch or a breath of silence in between.
public struct OnsetGate: Sendable {
    public var holdFrames: Int
    public var toleranceCents: Int
    private var current: Int? = nil
    private var run = 0
    private var fired = false

    public init(holdFrames: Int = 6, toleranceCents: Int = 50) { self.holdFrames = holdFrames; self.toleranceCents = toleranceCents }

    /// Feed one reading (nil = silence). Returns the MIDI note when a new note has just counted.
    public mutating func feed(_ r: PitchReading?) -> Int? {
        guard let r = r else { current = nil; run = 0; fired = false; return nil }
        guard abs(r.cents) <= toleranceCents else { run = 0; return nil }
        if r.midi == current {
            run += 1
            if run == holdFrames && !fired { fired = true; return r.midi }
            return nil
        }
        current = r.midi; run = 1; fired = false
        return holdFrames <= 1 ? { fired = true; return r.midi }() : nil
    }
    public mutating func reset() { current = nil; run = 0; fired = false }
}

/// A test-tone generator (sine with optional harmonics), handy for self-tests.
public func synthFrame(frequency: Double, sampleRate: Double, count: Int, harmonics: [Double] = [1, 0.5, 0.25]) -> [Float] {
    (0..<count).map { i in
        let t = Double(i) / sampleRate
        var v = 0.0
        for (k, amp) in harmonics.enumerated() { v += amp * sin(2 * .pi * frequency * Double(k + 1) * t) }
        return Float(v * 0.3)
    }
}
