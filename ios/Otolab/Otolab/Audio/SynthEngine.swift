// SynthEngine.swift — generated backing (and it says so in the UI). One
// AVAudioEngine; an AVAudioSourceNode renders the comp (simple additive piano
// voices, a triangle-ish bass, a click) sample-accurately from a beat clock,
// so tempo, looping and the count-in are exact. No allocation in the render
// block: voices live in a fixed pool and the sequence is swapped under a lock.
// The same engine owns the mic tap (MicAnalyzer) so input and output share one
// clock and one AVAudioSession.

import Foundation
import AVFoundation
import os
import JazzCore

struct BeatEvent { var beat: Double; var midi: Int; var duration: Double; var velocity: Double; var voice: CompVoice }

final class SynthEngine {
    let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let lock = OSAllocatedUnfairLock()
    private var sampleRate: Double = 48000

    // ---- sequence state (guarded by lock) ----
    private var events: [BeatEvent] = []
    private var nextEvent = 0
    private var loopStartBeat: Double = 0
    private var loopEndBeat: Double = 0        // exclusive; 0 = no loop
    private var sequenceEndBeat: Double = 0
    private var playing = false
    private var tempo: Double = 100
    private var playheadSamples: Double = 0    // samples since beat 0 (negative during count-in)
    private var startBeat: Double = 0
    private var masterGain: Float = 0.6
    private var compGain: Float = 1, bassGain: Float = 1, clickGain: Float = 0.7, melodyGain: Float = 1
    private var onLoopWrap: (() -> Void)?
    private var onEnd: (() -> Void)?
    private var wrapped = false, ended = false

    // ---- voice pool ----
    private struct Voice {
        var active = false
        var phase: Double = 0, inc: Double = 0
        var env: Float = 0, decay: Float = 0.9995, gain: Float = 0
        var remaining: Int = 0
        var kind: CompVoice = .comp
        var noise = false
    }
    private var voices = [Voice](repeating: Voice(), count: 32)
    private var rng = SystemRandomNumberGenerator()

    /// Current beat (read from the UI at ~30 Hz).
    var currentBeat: Double { lock.withLock { playheadSamples / samplesPerBeat } }
    var isPlaying: Bool { lock.withLock { playing } }
    private var samplesPerBeat: Double { sampleRate * 60 / tempo }

    init() {
        let format = engine.outputNode.outputFormat(forBus: 0)
        sampleRate = format.sampleRate > 0 ? format.sampleRate : 48000
        source = AVAudioSourceNode(format: AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frameCount: Int(frameCount), abl: abl); return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
    }

    func start() throws { if !engine.isRunning { engine.prepare(); try engine.start() } }
    func stopEngine() { engine.stop() }

    // MARK: transport

    func load(events ev: [CompEvent], tempo bpm: Double, loop: ClosedRange<Double>?, totalBeats: Double, onLoopWrap: (() -> Void)?, onEnd: (() -> Void)?) {
        let mapped = ev.flatMap { e in e.midi.map { BeatEvent(beat: e.beat, midi: $0, duration: e.duration, velocity: e.velocity, voice: e.voice) } }
            .sorted { $0.beat < $1.beat }
        lock.withLock {
            events = mapped; tempo = bpm
            loopStartBeat = loop?.lowerBound ?? 0; loopEndBeat = loop?.upperBound ?? 0
            sequenceEndBeat = totalBeats
            self.onLoopWrap = onLoopWrap; self.onEnd = onEnd
        }
    }
    func play(fromBeat beat: Double) {
        lock.withLock {
            startBeat = beat
            playheadSamples = beat * samplesPerBeat
            nextEvent = events.firstIndex { $0.beat >= beat } ?? events.count
            playing = true; wrapped = false; ended = false
            for i in voices.indices { voices[i].active = false }
        }
    }
    func stop() { lock.withLock { playing = false; for i in voices.indices { voices[i].env *= 0.5 } } }
    func setTempo(_ bpm: Double) { lock.withLock { let beat = playheadSamples / samplesPerBeat; tempo = bpm; playheadSamples = beat * samplesPerBeat } }
    func setGains(master: Float, comp: Float, bass: Float, click: Float, melody: Float = 1) { lock.withLock { masterGain = master; compGain = comp; bassGain = bass; clickGain = click; melodyGain = melody } }
    func setLoop(_ loop: ClosedRange<Double>?) { lock.withLock { loopStartBeat = loop?.lowerBound ?? 0; loopEndBeat = loop?.upperBound ?? 0 } }

    /// One-shot note (audition of a target, "hear it again").
    func audition(midi: Int, seconds: Double = 0.8, voice: CompVoice = .comp, velocity: Double = 0.8) {
        lock.withLock { trigger(midi: midi, durationSamples: Int(seconds * sampleRate), velocity: velocity, voice: voice) }
    }
    func audition(midis: [Int], gapSeconds: Double) {
        for (i, m) in midis.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + gapSeconds * Double(i)) { [weak self] in self?.audition(midi: m, seconds: gapSeconds * 0.9) }
        }
    }

    // MARK: render (audio thread)

    private func trigger(midi: Int, durationSamples: Int, velocity: Double, voice kind: CompVoice) {
        guard let slot = voices.firstIndex(where: { !$0.active }) ?? voices.indices.min(by: { voices[$0].remaining < voices[$1].remaining }) else { return }
        var v = Voice()
        v.active = true; v.kind = kind
        let f = midiToFrequency(Double(midi))
        v.inc = f / sampleRate
        v.remaining = max(durationSamples, Int(0.05 * sampleRate))
        v.gain = Float(velocity) * (kind == .bass ? 0.35 : kind == .click ? 0.5 : kind == .melody ? 0.3 : 0.22)
        v.env = 1
        switch kind {
        case .click: v.noise = true; v.decay = 0.9990; v.remaining = Int(0.03 * sampleRate)
        case .bass: v.decay = Float(pow(0.001, 1 / (Double(v.remaining) * 1.3)))
        default: v.decay = Float(pow(0.001, 1 / (Double(v.remaining) * 1.6)))
        }
        voices[slot] = v
    }

    private func render(frameCount: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 1, let l = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return }
        let r = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        lock.lock(); defer { lock.unlock() }
        let spb = samplesPerBeat
        for n in 0..<frameCount {
            if playing {
                let beat = playheadSamples / spb
                // fire due events
                while nextEvent < events.count, events[nextEvent].beat <= beat {
                    let e = events[nextEvent]
                    trigger(midi: e.midi, durationSamples: Int(e.duration * spb), velocity: e.velocity, voice: e.voice)
                    nextEvent += 1
                }
                playheadSamples += 1
                if loopEndBeat > loopStartBeat, beat >= loopEndBeat {
                    playheadSamples = loopStartBeat * spb
                    nextEvent = events.firstIndex { $0.beat >= loopStartBeat } ?? events.count
                    wrapped = true
                } else if loopEndBeat <= loopStartBeat, beat >= sequenceEndBeat, sequenceEndBeat > 0 {
                    playing = false; ended = true
                }
            }
            var s: Float = 0
            for i in voices.indices where voices[i].active {
                var v = voices[i]
                var sample: Float
                if v.noise {
                    sample = Float.random(in: -1...1, using: &rng)
                } else {
                    v.phase += v.inc; if v.phase >= 1 { v.phase -= 1 }
                    let p = v.phase
                    if v.kind == .bass {
                        // soft triangle + a touch of 2nd harmonic
                        let tri = Float(4 * abs(p - 0.5) - 1)
                        sample = tri * 0.8 + Float(sin(2 * .pi * p * 2)) * 0.15
                    } else {
                        sample = Float(sin(2 * .pi * p)) + 0.4 * Float(sin(4 * .pi * p)) + 0.15 * Float(sin(6 * .pi * p))
                    }
                }
                v.env *= v.decay
                v.remaining -= 1
                if v.remaining <= 0 { v.env *= 0.995 }
                if v.env < 0.0005 { v.active = false }
                let g = v.kind == .bass ? bassGain : v.kind == .click ? clickGain : v.kind == .melody ? melodyGain : compGain
                s += sample * v.env * v.gain * g
                voices[i] = v
            }
            s = max(-1, min(1, s * masterGain))
            l[n] = s; r?[n] = s
        }
        if wrapped { wrapped = false; let cb = onLoopWrap; DispatchQueue.main.async { cb?() } }
        if ended { ended = false; let cb = onEnd; DispatchQueue.main.async { cb?() } }
    }
}
