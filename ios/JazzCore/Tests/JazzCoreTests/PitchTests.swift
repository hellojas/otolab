import XCTest
@testable import JazzCore

final class PitchTests: XCTestCase {
    func testDetectsA440() {
        let d = PitchDetector(kind: .voice)
        let frame = synthFrame(frequency: 440, sampleRate: 44100, count: d.kind.windowSize)
        let r = d.detect(frame, sampleRate: 44100)!
        XCTAssertEqual(r.frequency, 440, accuracy: 2)
        XCTAssertEqual(r.midi, 69)
    }
    func testDetectsLowSax() {
        let d = PitchDetector(kind: .sax)
        let frame = synthFrame(frequency: 146.8, sampleRate: 44100, count: d.kind.windowSize)
        XCTAssertEqual(d.detect(frame, sampleRate: 44100)!.midi, 50)
    }
    func testSilenceIsNil() {
        let d = PitchDetector(kind: .voice)
        XCTAssertNil(d.detect([Float](repeating: 0, count: d.kind.windowSize), sampleRate: 44100))
    }
    func testOnsetGateHolds() {
        var g = OnsetGate(holdFrames: 3, toleranceCents: 50)
        let r = PitchReading(frequency: 440, midi: 69, cents: 0, clarity: 0.9)
        XCTAssertNil(g.feed(r)); XCTAssertNil(g.feed(r))
        XCTAssertEqual(g.feed(r), 69)
        XCTAssertNil(g.feed(r))  // same held note does not re-fire
    }
    func testFrequencyMidiRoundTrip() {
        XCTAssertEqual(midiToFrequency(60), 261.63, accuracy: 0.01)
        XCTAssertEqual(frequencyToMidi(261.63), 60, accuracy: 0.01)
    }
}
