import XCTest
@testable import JazzCore

final class ImportTests: XCTestCase {
    func testIRealBookPlainURL() {
        let url = "irealbook://Test%20Tune=Nobody=Medium%20Swing=C=n=*A[T44D-7 G7|C^7 |x|Z"
        let charts = IRealParser.charts(from: url)
        XCTAssertEqual(charts.count, 1)
        let c = charts[0]
        XCTAssertEqual(c.title, "Test Tune"); XCTAssertEqual(c.key.tonic, 0)
        XCTAssertEqual(c.bars.count, 3)
        XCTAssertEqual(c.bars[0].chords.map { $0.chord.symbolASCII(flats: true) }, ["Dm7", "G7"])
        XCTAssertEqual(c.bars[2].chords.first?.chord.symbolASCII(flats: true), "Cmaj7")
    }
    func testIRealChordConversion() {
        XCTAssertEqual(IRealParser.convertChord("Bbh7"), "Bbm7b5")
        XCTAssertEqual(IRealParser.convertChord("F#o7"), "Gbdim7")
        XCTAssertEqual(IRealParser.convertChord("A-^7"), "AmMaj7")
        XCTAssertEqual(IRealParser.convertChord("G7/B"), "G7/B")
        XCTAssertNil(IRealParser.convertChord("x"))
    }
    func testScrambleRoundTrip() {
        let plain = Array("[T44C^7 |A-7 |D-7 |G7 |C^7 |A-7 |D-7 |G7 |C^7 |A-7 |D-7 |G7 |C^7 |A-7 |D-7 |G7 |C^7 |A-7 |D-7 |G7 |")
        XCTAssertGreaterThan(plain.count, 50)
        let scrambled = IRealParser.unscramble(String(plain))
        // the transform is an involution on each 50-char chunk
        XCTAssertEqual(IRealParser.unscramble(scrambled), String(plain))
    }
    func testIRealKeyMinor() {
        XCTAssertEqual(IRealParser.parseKey("G-")?.mode, .minor)
        XCTAssertEqual(IRealParser.parseKey("Eb")?.tonic, 3)
    }
    func testMusicXMLHarmony() {
        let xml = """
        <?xml version="1.0"?>
        <score-partwise><work><work-title>XML Blues</work-title></work>
        <part id="P1">
        <measure number="1"><attributes><key><fifths>-1</fifths><mode>major</mode></key><time><beats>4</beats></time></attributes>
          <harmony><root><root-step>F</root-step></root><kind>dominant</kind></harmony></measure>
        <measure number="2"><harmony><root><root-step>B</root-step><root-alter>-1</root-alter></root><kind>dominant</kind></harmony></measure>
        <measure number="3"></measure>
        <measure number="4"><harmony><root><root-step>C</root-step></root><kind>minor-seventh</kind></harmony>
          <harmony><root><root-step>F</root-step></root><kind>dominant</kind><bass><bass-step>A</bass-step></bass></harmony></measure>
        </part></score-partwise>
        """
        let c = MusicXMLImporter.chart(from: Data(xml.utf8))!
        XCTAssertEqual(c.title, "XML Blues"); XCTAssertEqual(c.key.tonic, 5)
        XCTAssertEqual(c.bars.count, 4)
        XCTAssertEqual(c.bars[1].chords.first?.chord.symbolASCII(flats: true), "Bb7")
        XCTAssertEqual(c.bars[2].chords.first?.chord.symbolASCII(flats: true), "Bb7")   // held
        XCTAssertEqual(c.bars[3].chords.count, 2)
    }
}
