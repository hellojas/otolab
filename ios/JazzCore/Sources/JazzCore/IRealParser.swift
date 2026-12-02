// IRealParser.swift — read the files iReal Pro exports (irealbook:// and
// irealb:// URLs, also inside the HTML playlist export). No iReal Pro code is
// bundled: this parses the user's own export. Best effort on the chord-string
// grammar; unrecognised tokens are skipped rather than failing the import.
//
// Format (documented by the community, e.g. ireal-reader / pyRealParser):
//   irealb://Title=Composer=Style=Key=n=1r34LbKcu7<scrambled chords>==... 
//   irealbook://Title=Composer=Style=Key=n=<plain chords>
// Playlists join songs with "===" and may end with "=PlaylistName".

import Foundation

public enum IRealParser {
    /// Parse any text containing one or more iReal URLs (a .html playlist export, a pasted link).
    public static func charts(from text: String) -> [Chart] {
        var out: [Chart] = []
        for scheme in ["irealb://", "irealbook://"] {
            var search = text[...]
            while let r = search.range(of: scheme) {
                var tail = String(search[r.upperBound...])
                if let end = tail.firstIndex(where: { $0 == "\"" || $0 == "'" || $0 == "<" || $0 == ">" || $0 == "\n" }) { tail = String(tail[..<end]) }
                let decoded = tail.removingPercentEncoding ?? tail
                out += parseURLBody(decoded, scrambled: scheme == "irealb://")
                search = search[r.upperBound...]
            }
        }
        return out
    }

    static func parseURLBody(_ body: String, scrambled: Bool) -> [Chart] {
        var songs = body.components(separatedBy: "===")
        // a trailing playlist name has no '=' separated fields
        if let last = songs.last, !last.contains("=") { songs.removeLast() }
        return songs.compactMap { parseSong($0, scrambled: scrambled) }
    }

    static func parseSong(_ s: String, scrambled: Bool) -> Chart? {
        let f = s.components(separatedBy: "=")
        guard f.count >= 5 else { return nil }
        let title = f[0].trimmingCharacters(in: .whitespaces)
        let composer = f[1]
        let style = f[2]
        let keyStr = f[3]
        var chordField: String
        var tempo = 0
        if scrambled {
            // irealb: Title=Composer=Style=Key=n=1r34LbKcu7<scrambled>=...(=tempo=repeats)
            guard f.count >= 6 else { return nil }
            var body = f[5]
            if body.hasPrefix("1r34LbKcu7") { body = String(body.dropFirst(10)) } else { return nil }
            chordField = unscramble(body)
            if f.count >= 8, let t = Int(f[7]) { tempo = t }
        } else {
            // irealbook: Title=Composer=Style=Key=n=<chords>  (the "n" field is a placeholder)
            chordField = f.count >= 6 ? f[5] : f[4]
        }
        guard let key = parseKey(keyStr) else { return nil }
        let parsed = parseChordString(chordField, key: key)
        guard !parsed.sections.isEmpty else { return nil }
        let compStyle = mapStyle(style)
        let id = "ireal-" + title.lowercased().replacingOccurrences(of: " ", with: "-").filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return Chart(id: id, title: title.isEmpty ? "Untitled" : title, composer: composer, key: key, beatsPerBar: parsed.beatsPerBar,
                     style: compStyle, tempo: tempo > 0 ? tempo : defaultTempo(compStyle), sections: parsed.sections, source: "iReal Pro")
    }

    static func defaultTempo(_ s: CompStyle) -> Int {
        switch s { case .ballad: return 70; case .bossa, .latin: return 140; case .waltz: return 150; default: return 140 }
    }
    static func mapStyle(_ s: String) -> CompStyle {
        let l = s.lowercased()
        if l.contains("ballad") { return .ballad }
        if l.contains("bossa") || l.contains("samba") { return .bossa }
        if l.contains("latin") || l.contains("afro") || l.contains("calypso") || l.contains("mambo") { return .latin }
        if l.contains("waltz") { return .waltz }
        if l.contains("funk") || l.contains("rock") || l.contains("pop") || l.contains("even") || l.contains("straight") { return .straight }
        return .swing
    }

    public static func parseKey(_ k: String) -> Key? {
        var s = k.trimmingCharacters(in: .whitespaces)
        let minor = s.hasSuffix("-")
        if minor { s.removeLast() }
        guard let c = ChordSymbolParser.parse(s) else { return nil }
        return Key(tonic: c.root, mode: minor ? .minor : .major)
    }

    // MARK: scramble

    static func unscramble(_ s: String) -> String {
        var rest = Array(s)
        var out: [Character] = []
        while rest.count > 50 {
            let chunk = Array(rest.prefix(50))
            rest = Array(rest.dropFirst(50))
            if rest.count < 2 { out += chunk } else { out += obfusc50(chunk) }
        }
        out += rest
        return String(out)
    }
    static func obfusc50(_ s: [Character]) -> [Character] {
        var r = s
        for i in 0..<5 { r[i] = s[49 - i]; r[49 - i] = s[i] }
        for i in 10..<24 { r[i] = s[49 - i]; r[49 - i] = s[i] }
        return r
    }

    // MARK: chord string → sections

    struct Parsed { var sections: [Section]; var beatsPerBar: Int }

    /// Tokens: | [ ] { } Z  bars; *A *B *C *D *i *v  section marks; T44 time; N1/N2 endings;
    /// x = repeat previous bar; r = repeat previous two bars; p = slash (hold); n = N.C.;
    /// , = beat separator; s/l = size (ignored); U = coda / S = segno / Q = coda sign (ignored);
    /// (…) alternate chords (ignored); <…> text (ignored); Y = vertical space (ignored); W = root-only placeholder.
    static func parseChordString(_ raw: String, key: Key) -> Parsed {
        var s = raw.replacingOccurrences(of: "XyQ", with: "")   // empty-bar filler
        s = s.replacingOccurrences(of: "LZ", with: "|").replacingOccurrences(of: "Kcl", with: "|x")
        var beatsPerBar = 4
        var bars: [[String]] = []           // tokens per bar
        var cur: [String] = []
        var sectionStarts: [Int: String] = [:]
        var pendingSection: String? = nil
        var i = s.startIndex
        func endBar() { bars.append(cur); cur = [] }
        func noteSection() { if let p = pendingSection { sectionStarts[bars.count] = p; pendingSection = nil } }
        var chordBuf = ""
        func flushChord() {
            if !chordBuf.isEmpty { cur.append(chordBuf); chordBuf = "" }
        }
        while i < s.endIndex {
            let c = s[i]
            switch c {
            case "|", "[", "]", "{", "}", "Z":
                flushChord()
                if !cur.isEmpty { noteSection(); endBar() }
                i = s.index(after: i)
            case "*":
                flushChord()
                let n = s.index(after: i)
                if n < s.endIndex { pendingSection = String(s[n]); i = s.index(after: n) } else { i = n }
            case "T":
                flushChord()
                let a = s.index(after: i)
                if a < s.endIndex, let b = Optional(s.index(after: a)), b < s.endIndex, let top = Int(String(s[a])) {
                    beatsPerBar = top == 1 ? 12 : top   // T12 (12/8) reads as 1 then 2
                    if top == 1, let two = Int(String(s[b])), two == 2 { beatsPerBar = 12 }
                    i = s.index(after: b)
                } else { i = a }
            case "N":
                flushChord()
                i = s.index(after: i)
                if i < s.endIndex, s[i].isNumber { i = s.index(after: i) }
            case "x":
                flushChord()
                if let last = bars.last, !last.isEmpty { cur = last }
                i = s.index(after: i)
            case "r":
                flushChord()
                if bars.count >= 2 { cur = bars[bars.count - 2]; noteSection(); endBar(); cur = bars[bars.count - 2] }
                i = s.index(after: i)
            case "p":
                flushChord()
                cur.append("%")
                i = s.index(after: i)
            case "n":
                flushChord()
                cur.append("NC")
                i = s.index(after: i)
            case ",", " ", "s", "l", "U", "S", "Q", "Y", "f":
                flushChord()
                i = s.index(after: i)
            case "<":
                flushChord()
                if let close = s[i...].firstIndex(of: ">") { i = s.index(after: close) } else { i = s.endIndex }
            case "(":
                flushChord()
                if let close = s[i...].firstIndex(of: ")") { i = s.index(after: close) } else { i = s.endIndex }
            case "W":
                flushChord()
                cur.append("%")
                i = s.index(after: i)
            default:
                chordBuf.append(c)
                i = s.index(after: i)
            }
        }
        flushChord()
        if !cur.isEmpty { noteSection(); endBar() }

        // tokens → bar strings in our grammar
        var prevChord: String? = nil
        var barStrs: [String] = []
        for toks in bars {
            var chords: [String] = []
            for t in toks {
                if t == "%" || t == "NC" { if let p = prevChord { chords.append(p) }; continue }
                if let conv = convertChord(t) { chords.append(conv); prevChord = conv }
            }
            if chords.isEmpty, let p = prevChord { chords = [p] }
            // collapse "C C" (a held chord written per beat)
            var collapsed: [String] = []
            for ch in chords where collapsed.last != ch { collapsed.append(ch) }
            if chords.count > 1 && collapsed.count == 1 { chords = collapsed }
            barStrs.append(chords.joined(separator: " "))
        }
        var sections: [Section] = []
        let starts = sectionStarts.keys.sorted()
        if starts.isEmpty || starts.first != 0 {
            let end = starts.first ?? barStrs.count
            if end > 0 { sections.append(Section("", Array(barStrs[0..<end]))) }
        }
        for (k, st) in starts.enumerated() {
            let end = k + 1 < starts.count ? starts[k + 1] : barStrs.count
            if st < end { sections.append(Section(sectionStarts[st] ?? "", Array(barStrs[st..<end]))) }
        }
        sections = sections.filter { !$0.bars.isEmpty }
        return Parsed(sections: sections, beatsPerBar: beatsPerBar == 12 ? 4 : beatsPerBar)
    }

    /// iReal chord spelling → ours: "C^7"→Cmaj7, "D-7"→Dm7, "Gh7"→Gm7b5, "Bo7"→Bdim7, "F7b9"→F7b9, "A-^7"→AmMaj7, "C6/9"→C6/9, "G7/B"→G7/B.
    static func convertChord(_ t: String) -> String? {
        guard let first = t.first, "ABCDEFG".contains(first) else { return nil }
        var s = t
        s = s.replacingOccurrences(of: "-^7", with: "mMaj7").replacingOccurrences(of: "^7", with: "maj7").replacingOccurrences(of: "^9", with: "maj9")
             .replacingOccurrences(of: "^", with: "maj7").replacingOccurrences(of: "-", with: "m").replacingOccurrences(of: "h7", with: "m7b5")
             .replacingOccurrences(of: "h", with: "m7b5").replacingOccurrences(of: "o7", with: "dim7").replacingOccurrences(of: "o", with: "dim")
             .replacingOccurrences(of: "+", with: "#5").replacingOccurrences(of: "sus", with: "sus4").replacingOccurrences(of: "sus44", with: "sus4")
             .replacingOccurrences(of: "7sus4", with: "7sus4").replacingOccurrences(of: "alt", with: "7alt").replacingOccurrences(of: "77alt", with: "7alt")
        guard let c = ChordSymbolParser.parse(s) else { return nil }
        return c.symbolASCII(flats: true)
    }
}
