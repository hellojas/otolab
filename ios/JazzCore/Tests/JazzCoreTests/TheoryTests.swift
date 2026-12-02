import XCTest
@testable import JazzCore

final class TheoryTests: XCTestCase {
    func testChordParsing() {
        let c = ChordSymbolParser.parse("Dm7")!
        XCTAssertEqual(c.root, 2); XCTAssertEqual(c.quality.name, "m7")
        XCTAssertEqual(Set(c.pitchClasses), Set([2, 5, 9, 0]))
        XCTAssertEqual(ChordSymbolParser.parse("Bbmaj7")!.root, 10)
        XCTAssertEqual(ChordSymbolParser.parse("F#7b9")!.quality.name, "7b9")
        XCTAssertEqual(ChordSymbolParser.parse("Gm7b5")!.quality.family, .halfDiminished)
        XCTAssertEqual(ChordSymbolParser.parse("G7/B")!.bass, 11)
        XCTAssertNil(ChordSymbolParser.parse("H7"))
    }

    func testGuideTonesOfDominant() {
        let g7 = Chord(7, "7")
        XCTAssertEqual(Set(g7.guideToneIntervals), Set([4, 10]))
        XCTAssertTrue(g7.quality.isDominant)
    }

    func testTargetsGuideTonesOver251() {
        let chart = ChartLibrary.chart(id: "ex-251")!
        let t = TargetEngine.targets(.guideTones, over: chart)
        XCTAssertEqual(t.count, chart.timeline.count)
        // Dm7 guide tones: F and C
        XCTAssertEqual(Set(t[0].map { $0.pitchClass }), Set([5, 0]))
    }

    func testDigitalPatternOrdered() {
        let c = Chord(0, "maj7")
        let t = TargetEngine.targets(.digital1235, over: c, beats: 4, prevMidi: nil, next: nil)
        XCTAssertEqual(t.map { $0.pitchClass }, [0, 2, 4, 7])
        XCTAssertTrue(Concept.digital1235.ordered)
    }

    func testBarryHarrisScales() {
        XCTAssertEqual(Scales.majorSixthDiminished.count, 8)
        XCTAssertEqual(Scales.dominantBebopDescending.first, 12)
    }

    func testChordSessionGrading() {
        var s = ChordSession(targets: [Target(pitchClass: 0, interval: 0, label: "1", midi: 60), Target(pitchClass: 4, interval: 4, label: "3", midi: 64)], ordered: false)
        XCTAssertEqual(s.grade(midi: 60).result, .hit)
        XCTAssertEqual(s.grade(midi: 61).result, .miss)
        XCTAssertEqual(s.grade(midi: 76).result, .hit)   // octave-free
        XCTAssertTrue(s.complete)
        XCTAssertTrue(s.passed)
    }

    func testTransposition() {
        XCTAssertEqual(Transposition.eFlat.writtenShift, 9)
        XCTAssertEqual(Transposition.bFlat.writtenShift, 2)
        let chart = ChartLibrary.chart(id: "ex-blues-f")!
        let up = chart.transposed(by: 2)
        XCTAssertEqual(up.key.tonic, 7)
    }

    func testChartTimelineAndSections() {
        let chart = ChartLibrary.chart(id: "ex-rhythm-a")!
        XCTAssertEqual(chart.totalBeats, Double(chart.barCount * 4))
        XCTAssertFalse(chart.timeline.isEmpty)
        XCTAssertEqual(chart.sectionRanges.count, chart.sections.count)
    }

    func testKeyGuess() {
        let chords = ChordSymbolParser.parseProgression("Dm7 G7 Cmaj7 Cmaj7")
        XCTAssertEqual(guessKey(from: chords)?.tonic, 0)
    }

    func testWalkingBassLandsOnChordTones() {
        let line = TargetEngine.walkingBass(Chord(2, "m7"), beats: 4, next: Chord(7, "7"))
        XCTAssertEqual(line.count, 4)
        XCTAssertEqual(line[0].pitchClass, 2)  // root on 1
    }

    func testAccompanimentCountIn() {
        let chart = ChartLibrary.chart(id: "ex-251")!
        let ev = Accompaniment.events(for: chart, style: .swing, countIn: true, bars: nil)
        XCTAssertTrue(ev.contains { $0.beat < 0 })
        XCTAssertTrue(ev.contains { $0.voice == .bass })
    }
}
