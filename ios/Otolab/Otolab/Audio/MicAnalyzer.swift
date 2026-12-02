// MicAnalyzer.swift — taps the engine's input node, downmixes to mono Float,
// windows the stream and runs JazzCore's PitchDetector + OnsetGate. Emits a
// MIDI note only when a note is in tune within tolerance and held a moment.
// Monophonic by design (voice, horn, one piano hand, pedal up). Voice
// processing is explicitly OFF — it would eat the attacks we grade.

import Foundation
import AVFoundation
import JazzCore

final class MicAnalyzer {
    private let engine: AVAudioEngine
    private var detector: PitchDetector
    private var gate: OnsetGate
    private var ring: [Float] = []
    private var converter: AVAudioConverter?
    private let queue = DispatchQueue(label: "otolab.mic", qos: .userInteractive)
    private(set) var running = false
    var onNote: ((Int, PitchReading) -> Void)?
    var onReading: ((PitchReading?) -> Void)?    // for the optional trace (off by default)
    private(set) var inputLevel: Float = 0
    var recorder: TakeRecorder?
    private(set) var inputFormat: AVAudioFormat?

    init(engine: AVAudioEngine, kind: InputKind, toleranceCents: Int) {
        self.engine = engine
        detector = PitchDetector(kind: kind)
        gate = OnsetGate(holdFrames: kind == .voice ? 5 : 4, toleranceCents: toleranceCents)
    }

    func configure(kind: InputKind, toleranceCents: Int) {
        queue.sync { detector = PitchDetector(kind: kind); gate = OnsetGate(holdFrames: kind == .voice ? 5 : 4, toleranceCents: toleranceCents); ring.removeAll() }
    }

    func start() throws {
        guard !running else { return }
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled { try? input.setVoiceProcessingEnabled(false) }
        let inFormat = input.outputFormat(forBus: 0)
        inputFormat = inFormat
        guard inFormat.sampleRate > 0 else { throw NSError(domain: "otolab.mic", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone input on this route."]) }
        let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: inFormat.sampleRate, channels: 1, interleaved: false)!
        converter = inFormat.channelCount == 1 && inFormat.commonFormat == .pcmFormatFloat32 ? nil : AVAudioConverter(from: inFormat, to: mono)
        let window = detector.kind.windowSize
        let hop = window / 4
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(hop), format: inFormat) { [weak self] buffer, _ in
            guard let self else { return }
            self.recorder?.write(buffer)
            self.queue.async {
                let samples = self.monoSamples(buffer, target: mono)
                var peak: Float = 0
                for s in samples { peak = max(peak, abs(s)) }
                self.inputLevel = peak
                self.ring.append(contentsOf: samples)
                while self.ring.count >= window {
                    let frame = Array(self.ring.prefix(window))
                    self.ring.removeFirst(min(hop, self.ring.count))
                    let reading = self.detector.detect(frame, sampleRate: inFormat.sampleRate)
                    let fired = self.gate.feed(reading)
                    DispatchQueue.main.async {
                        self.onReading?(reading)
                        if let m = fired, let r = reading { self.onNote?(m, r) }
                    }
                }
            }
        }
        running = true
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        running = false
        queue.async { self.ring.removeAll() }
    }

    private func monoSamples(_ buffer: AVAudioPCMBuffer, target: AVAudioFormat) -> [Float] {
        if let conv = converter {
            let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: buffer.frameLength)!
            var err: NSError?
            var consumed = false
            conv.convert(to: out, error: &err) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true; status.pointee = .haveData; return buffer
            }
            guard err == nil, let p = out.floatChannelData else { return [] }
            return Array(UnsafeBufferPointer(start: p[0], count: Int(out.frameLength)))
        }
        guard let p = buffer.floatChannelData else { return [] }
        return Array(UnsafeBufferPointer(start: p[0], count: Int(buffer.frameLength)))
    }
}
