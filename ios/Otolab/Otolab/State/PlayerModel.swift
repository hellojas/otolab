// PlayerModel.swift — the three-mode player.
//   Demo       : backing + the computed target line, in time. Listen.
//   Practice   : one chord at a time; the app waits for your note (mic or tap)
//                and NEVER advances on the clock. Clean chord → next chord.
//   Play along : backing runs; your notes are graded against the chord under
//                the playhead; feedback comes AFTER the take, per bar.
// Tap-a-bar sets the start; a section or any bar range loops. Focus mode
// strips the screen to the current chord + targets + transport.

import Foundation
import SwiftUI
import SwiftData
import JazzCore

enum PlayerMode: String, CaseIterable, Identifiable {
    case demo, practice, playAlong
    var id: String { rawValue }
    var title: String { self == .playAlong ? "Play along" : rawValue.capitalized }
    var icon: String { switch self { case .demo: return "ear"; case .practice: return "hand.point.up.left"; case .playAlong: return "play.circle" } }
    var blurb: String {
        switch self {
        case .demo: return "Hear the line over the backing."
        case .practice: return "Waits for your note. Never moves on the clock."
        case .playAlong: return "In time. Feedback after the take."
        }
    }
}

enum FailCause: String, CaseIterable, Identifiable {
    case notHeard = "couldn't hear it", fingers = "fingers / technique", tooFast = "too fast", lostPlace = "lost my place in the form", range = "out of my range", other
    var id: String { rawValue }
}
enum RecoveryStep: String, CaseIterable, Identifiable {
    case hearAgain = "hear it again", sing = "sing it first", halfTempo = "half tempo", oneBar = "just this bar"
    var id: String { rawValue }
    var icon: String { switch self { case .hearAgain: return "ear"; case .sing: return "mic"; case .halfTempo: return "tortoise"; case .oneBar: return "square.dashed" } }
}

struct BarResult: Identifiable {
    var id: Int { bar }
    var bar: Int
    var hits: Int
    var misses: Int
    var targets: Int
    var passed: Bool
    var missedLabels: [String]
}

@Observable
final class PlayerModel {
    // configuration
    var chart: Chart
    var concept: Concept
    var keyShift: Int = 0                       // semitones relative to the chart's key
    var tempo: Int
    var style: CompStyle
    var mode: PlayerMode = .practice
    var loop: ClosedRange<Int>? = nil           // bars
    var focusMode = false
    var micOn = false
    var countIn = true
    var showTrace = false
    var instrument: Instrument = .piano
    var toleranceCents: Int = 35
    var item: PracticeItem? = nil

    // live state
    private(set) var isPlaying = false
    private(set) var currentBeat: Double = 0
    private(set) var currentChordIndex: Int = 0
    private(set) var sessions: [ChordSession] = []
    private(set) var lastNote: (midi: Int, result: NoteResult)? = nil
    private(set) var takeResults: [BarResult]? = nil
    private(set) var takeClean = false
    private(set) var tapStartBar: Int = 0
    var offer: ProgressionOffer? = nil
    var showRecovery = false
    var cause: FailCause? = nil
    var liveReading: PitchReading? = nil
    var micError: String? = nil
    var sungFirst = false
    private var takeHadNotes = false
    private var uiTimer: Timer?
    private var takeMidiLog: [Int] = []
    private var takeRecorded = false

    init(chart: Chart, concept: Concept, tempo: Int, instrument: Instrument) {
        self.chart = chart; self.concept = concept; self.tempo = tempo; self.style = chart.style; self.instrument = instrument
        self.toleranceCents = instrument.inputKind.defaultToleranceCents
        rebuild()
    }

    // MARK: derived

    var playedChart: Chart { chart.transposed(by: keyShift) }
    var timeline: [Chart.TimelineChord] { playedChart.timeline }
    var targets: [[Target]] { TargetEngine.targets(concept, over: playedChart) }
    var flats: Bool { playedChart.key.usesFlats }
    var transposition: Transposition { instrument.transposition }
    var currentChord: Chart.TimelineChord? { timeline.indices.contains(currentChordIndex) ? timeline[currentChordIndex] : nil }
    var currentTargets: [Target] { targets.indices.contains(currentChordIndex) ? targets[currentChordIndex] : [] }
    var currentBar: Int { currentChord?.bar ?? 0 }
    var loopBeats: ClosedRange<Double>? {
        guard let l = loop else { return nil }
        let bpb = Double(playedChart.beatsPerBar)
        return (Double(l.lowerBound) * bpb)...(Double(l.upperBound + 1) * bpb)
    }
    var activeBars: ClosedRange<Int> { loop ?? 0...(max(0, playedChart.barCount - 1)) }
    var keyName: String { playedChart.key.name }
    /// Written name for the player's instrument (concert shown separately in the UI).
    func written(_ midi: Int) -> String { midiName(midi + transposition.writtenShift, flats: flats) }
    func writtenPC(_ pc: PitchClass) -> String { pcName(pc + transposition.writtenShift, flats: flats) }

    private func rebuild() {
        sessions = targets.map { ChordSession(targets: $0, ordered: concept.ordered) }
        takeResults = nil; takeClean = false; lastNote = nil; offer = nil; showRecovery = false; cause = nil; takeHadNotes = false; takeMidiLog = []; takeRecorded = false
        currentChordIndex = firstChordIndex(inBar: tapStartBar)
    }
    func firstChordIndex(inBar bar: Int) -> Int { timeline.firstIndex { $0.bar >= bar } ?? 0 }

    // MARK: configuration changes (each rebuilds — one variable at a time is the caller's job)

    func set(chart: Chart) { stop(nil); self.chart = chart; style = chart.style; loop = nil; tapStartBar = 0; rebuild() }
    func set(concept: Concept) { stop(nil); self.concept = concept; rebuild() }
    func set(keyShift k: Int) { stop(nil); keyShift = ((k % 12) + 12) % 12; rebuild() }
    func set(tempo t: Int, synth: SynthEngine) { tempo = max(40, min(300, t)); synth.setTempo(Double(tempo)) }
    func tapBar(_ bar: Int) { tapStartBar = bar; if !isPlaying { currentChordIndex = firstChordIndex(inBar: bar) } }
    func toggleLoop(bars: ClosedRange<Int>) { loop = loop == bars ? nil : bars; tapStartBar = loop?.lowerBound ?? tapStartBar; if !isPlaying { currentChordIndex = firstChordIndex(inBar: tapStartBar) } }
    func loopSection(_ s: (name: String, first: Int, last: Int)) { toggleLoop(bars: s.first...s.last) }
    func loopOneBar() { toggleLoop(bars: currentBar...currentBar) }

    // MARK: transport

    func play(synth: SynthEngine) {
        guard !isPlaying else { return }
        try? synth.start()
        let bars = loop
        let bpb = Double(playedChart.beatsPerBar)
        var events: [CompEvent] = []
        switch mode {
        case .demo:
            events = Accompaniment.events(for: playedChart, style: style, countIn: countIn, bars: bars)
            for (i, tc) in timeline.enumerated() where bars.map({ $0.contains(tc.bar) }) ?? true {
                let ts = targets[i]
                let isBass = concept == .walkingBass
                let step: Double = isBass ? 1 : min(tc.duration / Double(max(1, ts.count)), 1)
                for (j, t) in ts.enumerated() {
                    events.append(CompEvent(beat: tc.startBeat + (t.beat ?? Double(j) * step), voice: .melody, midi: [t.midi], duration: step * 0.9, velocity: 0.85))
                }
            }
        case .playAlong:
            events = Accompaniment.events(for: playedChart, style: style, countIn: countIn, bars: bars)
        case .practice:
            events = []   // Practice mode has no clock
        }
        rebuild()
        takeHadNotes = false
        let startBeat = Double(tapStartBar) * bpb - (countIn && mode != .practice ? bpb : 0)
        synth.load(events: events, tempo: Double(tempo), loop: loopBeats, totalBeats: Double(activeBars.upperBound + 1) * bpb,
                   onLoopWrap: { [weak self] in self?.loopWrapped() },
                   onEnd: { [weak self] in self?.reachedEnd(synth: synth) })
        isPlaying = true
        if mode == .practice {
            currentChordIndex = firstChordIndex(inBar: tapStartBar)
            auditionCurrentChord(synth: synth)
        } else {
            synth.play(fromBeat: startBeat)
            uiTimer?.invalidate()
            uiTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.pollBeat(synth: synth) }
        }
    }

    func stop(_ synth: SynthEngine?) {
        synth?.stop()
        uiTimer?.invalidate(); uiTimer = nil
        if isPlaying, mode != .demo, takeHadNotes { summarizeTake() }
        isPlaying = false
    }

    private func pollBeat(synth: SynthEngine) {
        currentBeat = synth.currentBeat
        if let idx = timeline.lastIndex(where: { $0.startBeat <= currentBeat + 0.02 }), idx != currentChordIndex, currentBeat >= 0 {
            currentChordIndex = idx
        }
    }
    private func loopWrapped() {
        // Play along: a loop pass is a take — summarize and keep going with fresh sessions
        if mode == .playAlong, takeHadNotes { summarizeTake(); sessions = targets.map { ChordSession(targets: $0, ordered: concept.ordered) }; takeHadNotes = false }
    }
    private func reachedEnd(synth: SynthEngine) {
        uiTimer?.invalidate(); uiTimer = nil
        if mode != .demo, takeHadNotes { summarizeTake() }
        isPlaying = false
    }

    // MARK: notes in (mic or tap)

    func noteIn(midi: Int, synth: SynthEngine) {
        guard isPlaying, mode != .demo, sessions.indices.contains(currentChordIndex) else { return }
        takeHadNotes = true
        takeMidiLog.append(midi)
        let r = sessions[currentChordIndex].grade(midi: midi)
        lastNote = (midi, r.result)
        if mode == .practice, sessions[currentChordIndex].complete {
            advanceChord(synth: synth)
        }
    }

    private func advanceChord(synth: SynthEngine) {
        let bars = activeBars
        var next = currentChordIndex + 1
        if next >= timeline.count || !bars.contains(timeline[next].bar) {
            // end of the active range: that's a take
            summarizeTake()
            if loop != nil {
                sessions = targets.map { ChordSession(targets: $0, ordered: concept.ordered) }
                next = firstChordIndex(inBar: bars.lowerBound)
            } else { isPlaying = false; return }
        }
        currentChordIndex = next
        lastNote = nil
        auditionCurrentChord(synth: synth)
    }

    /// Practice mode plays the chord (bass + voicing) so you hear what you are aiming into — not the answer.
    func auditionCurrentChord(synth: SynthEngine) {
        guard let tc = currentChord else { return }
        for e in Accompaniment.auditionEvents(chord: tc.chord, targets: [], beats: 2, isBass: concept == .walkingBass) where e.voice != .melody {
            for m in e.midi { synth.audition(midi: m, seconds: 1.2, voice: e.voice, velocity: e.velocity) }
        }
    }
    /// "Hear it again": the target line for the current chord.
    func auditionTargets(synth: SynthEngine) {
        guard let tc = currentChord else { return }
        auditionCurrentChord(synth: synth)
        let gap = 60.0 / Double(tempo) * 0.75
        synth.audition(midis: currentTargets.map(\.midi), gapSeconds: gap)
        _ = tc
    }

    // MARK: take summary + progression

    private func summarizeTake() {
        var results: [BarResult] = []
        let bars = activeBars
        for bar in bars {
            let idxs = timeline.indices.filter { timeline[$0].bar == bar }
            guard !idxs.isEmpty else { continue }
            var hits = 0, misses = 0, n = 0, passed = true
            var missed: [String] = []
            for i in idxs {
                let s = sessions[i]
                hits += s.hits.count; misses += s.misses; n += s.targets.count
                if !s.passed { passed = false }
                for (k, t) in s.targets.enumerated() where !s.hits.contains(k) { missed.append(t.label) }
            }
            results.append(BarResult(bar: bar, hits: hits, misses: misses, targets: n, passed: passed, missedLabels: missed))
        }
        takeResults = results
        takeClean = results.allSatisfy(\.passed) && !results.isEmpty
        if !takeClean { showRecovery = true }
    }

    /// Persist the take and ask the progression rules for an offer (one lever only).
    func recordTake(ctx: ModelContext, profile: Profile, app: AppModel) {
        guard let results = takeResults, !takeRecorded else { return }
        takeRecorded = true
        let t = TakeRecord()
        t.chartID = chart.id; t.conceptRaw = concept.rawValue; t.keyShift = keyShift; t.tempo = tempo; t.modeRaw = mode.rawValue
        t.barsAttempted = results.count; t.barsClean = results.filter(\.passed).count
        t.hits = results.reduce(0) { $0 + $1.hits }; t.misses = results.reduce(0) { $0 + $1.misses }
        t.clean = takeClean; t.causeRaw = cause?.rawValue ?? ""; t.sungFirst = sungFirst
        ctx.insert(t)
        guard let item else { return }
        var p = item.progress
        var m = item.matrix
        m.record(key: playedChart.key.tonic, tempo: tempo, clean: takeClean)
        item.matrix = m
        item.lastPracticed = Date()
        let o = ProgressionEngine.afterTake(clean: takeClean, item: &p, rules: profile.rules,
                                            keysDoneToday: app.todayLog?.newKeysToday ?? 0, redDay: app.redDay)
        item.progress = p
        offer = o
    }

    func accept(offer o: ProgressionOffer, ctx: ModelContext, profile: Profile, app: AppModel, synth: SynthEngine) {
        guard let item else { return }
        var p = item.progress
        ProgressionEngine.apply(o, to: &p, rules: profile.rules)
        item.progress = p
        let entry = ChangeLogEntry(item: item.title, lever: o.lever, from: o.from, to: o.to, trigger: o.trigger, why: o.why)
        ctx.insert(ChangeLogRecord(entry))
        switch o.lever {
        case .key:
            let nextKey = profile.rules.keyOrder.keys[p.keyIndex]
            set(keyShift: nextKey - chart.key.tonic)
            app.todayLog?.newKeysToday += 1
        case .tempo: set(tempo: p.tempo, synth: synth)
        default: break
        }
        offer = nil
    }
    func decline(offer o: ProgressionOffer, ctx: ModelContext) {
        if let item {
            ctx.insert(ChangeLogRecord(ChangeLogEntry(item: item.title, lever: .hold, from: o.from, to: o.from, trigger: .userOverride, why: "declined: \(o.to) offered after \(o.why)")))
        }
        offer = nil
    }

    /// Close the take summary. A pending offer that was not answered is logged as declined.
    func clearTake(ctx: ModelContext) {
        if let o = offer { decline(offer: o, ctx: ctx) }
        takeResults = nil; showRecovery = false
    }

    // MARK: recovery (failed-take order: hear again → sing → half tempo → one bar)

    func recover(_ step: RecoveryStep, synth: SynthEngine, ctx: ModelContext) {
        showRecovery = false
        if let r = takeResults?.first(where: { !$0.passed }) { tapBar(r.bar) }
        switch step {
        case .hearAgain: currentChordIndex = firstChordIndex(inBar: tapStartBar); auditionTargets(synth: synth)
        case .sing: sungFirst = true; micOn = false   // tap or sing along; the mic gate is rejoined when the user turns it back on
        case .halfTempo: set(tempo: max(40, tempo / 2), synth: synth)
        case .oneBar: if let r = takeResults?.first(where: { !$0.passed }) { loop = r.bar...r.bar }
        }
    }
}
