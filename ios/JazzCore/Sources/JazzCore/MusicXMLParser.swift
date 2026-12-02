// MusicXMLParser.swift — chord symbols from a MusicXML file (<harmony>
// elements per <measure>), via Foundation's XMLParser. Melody notes are
// ignored in v1: the import produces a playable chart of changes.

import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public enum MusicXMLImporter {
    public static func chart(from data: Data, title fallback: String = "MusicXML import") -> Chart? {
        let p = XMLParser(data: data)
        let d = Delegate()
        p.delegate = d
        guard p.parse() || !d.measures.isEmpty else { return nil }
        let measures = d.measures.filter { !$0.isEmpty || true }
        guard !measures.isEmpty else { return nil }
        var prev: String? = nil
        var bars: [String] = []
        for m in measures {
            var toks = m
            if toks.isEmpty, let p = prev { toks = [p] }
            prev = toks.last ?? prev
            bars.append(toks.joined(separator: " "))
        }
        let chords = bars.flatMap { ChordSymbolParser.parseProgression($0) }
        guard !chords.isEmpty else { return nil }
        let key = d.key ?? guessKey(from: chords) ?? Key(tonic: chords[0].root)
        let title = d.title.isEmpty ? fallback : d.title
        let id = "xml-" + title.lowercased().replacingOccurrences(of: " ", with: "-").filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return Chart(id: id, title: title, composer: d.composer, key: key, beatsPerBar: d.beats ?? 4, style: .swing,
                     tempo: d.tempo ?? 120, sections: [Section("", bars)], source: "MusicXML")
    }

    static let stepPC: [String: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
    static let kindMap: [String: String] = [
        "major": "", "minor": "m", "augmented": "aug", "diminished": "dim", "dominant": "7", "major-seventh": "maj7",
        "minor-seventh": "m7", "diminished-seventh": "dim7", "augmented-seventh": "7#5", "half-diminished": "m7b5",
        "major-minor": "mMaj7", "major-sixth": "6", "minor-sixth": "m6", "dominant-ninth": "9", "major-ninth": "maj9",
        "minor-ninth": "m9", "dominant-11th": "m11", "minor-11th": "m11", "dominant-13th": "13", "suspended-second": "sus2",
        "suspended-fourth": "sus4", "power": "", "none": "",
    ]

    final class Delegate: NSObject, XMLParserDelegate {
        var measures: [[String]] = []
        var current: [String] = []
        var inHarmony = false, inRoot = false, inBass = false, inKey = false, inTime = false
        var rootStep = "", rootAlter = 0, bassStep = "", bassAlter = 0, kind = "", kindText = ""
        var degreeAlters: [String] = []
        var text = ""
        var fifths: Int? = nil, modeStr = ""
        var beats: Int? = nil
        var tempo: Int? = nil
        var title = "", composer = ""
        var inMovementTitle = false, inCreator = false
        var key: Key? {
            guard let f = fifths else { return nil }
            let minor = modeStr == "minor"
            let tonic = mod12(f * 7 + (minor ? 9 : 0))
            return Key(tonic: tonic, mode: minor ? .minor : .major)
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            text = ""
            switch name {
            case "measure": current = []
            case "harmony": inHarmony = true; rootStep = ""; rootAlter = 0; bassStep = ""; bassAlter = 0; kind = ""; kindText = ""; degreeAlters = []
            case "root": inRoot = true
            case "bass": inBass = true
            case "key": inKey = true
            case "time": inTime = true
            case "kind": kindText = attributes["text"] ?? ""
            case "sound": if let t = attributes["tempo"], let v = Double(t) { tempo = Int(v) }
            case "movement-title", "work-title": inMovementTitle = true
            case "creator": inCreator = (attributes["type"] ?? "composer") == "composer"
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch name {
            case "root-step": rootStep = t
            case "root-alter": rootAlter = Int(Double(t) ?? 0)
            case "bass-step": bassStep = t
            case "bass-alter": bassAlter = Int(Double(t) ?? 0)
            case "root": inRoot = false
            case "bass": inBass = false
            case "kind": kind = t
            case "fifths": if inKey { fifths = Int(t) }
            case "mode": if inKey { modeStr = t }
            case "key": inKey = false
            case "beats": if inTime { beats = Int(t) }
            case "time": inTime = false
            case "movement-title", "work-title": if inMovementTitle, title.isEmpty { title = t }; inMovementTitle = false
            case "creator": if inCreator, composer.isEmpty { composer = t }; inCreator = false
            case "harmony":
                inHarmony = false
                guard let pc = MusicXMLImporter.stepPC[rootStep] else { return }
                var q = MusicXMLImporter.kindMap[kind] ?? ""
                if !kindText.isEmpty, let parsed = ChordSymbolParser.parse("C" + kindText) { q = parsed.quality.name }
                var sym = pcNameASCII(pc + rootAlter, flats: true) + q
                if let bpc = MusicXMLImporter.stepPC[bassStep] { sym += "/" + pcNameASCII(bpc + bassAlter, flats: true) }
                current.append(sym)
            case "measure": measures.append(current)
            default: break
            }
        }
    }
}
