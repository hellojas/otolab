// OnboardingView.swift — two questions, then a five-step assessment that IS the
// first rung of the ladder. No max-effort test, no mic prompt at launch: the
// mic is offered in context at the sing-back step and can be skipped (tap).

import SwiftUI
import SwiftData
import JazzCore

struct OnboardingView: View {
    @Bindable var profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @State private var step = 0
    @State private var result = AssessmentResult()
    @State private var sung: [Int] = []
    @State private var micOn = false
    @State private var micError: String?
    @State private var cycleKeyIndex = 0
    @State private var cycleSession: ChordSession? = nil
    @State private var cycleChordIndex = 0
    @State private var cycleTempo = 80
    @State private var tuneChoice = "ex-blues-basic"
    @State private var minutes = 30
    @State private var days: Set<Int> = [2, 3, 4, 5, 6, 7]
    @State private var classDay: Int? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ProgressView(value: Double(step), total: 6).tint(.accentColor)
                    switch step {
                    case 0: welcome
                    case 1: singBack
                    case 2: guideToneCycle
                    case 3: tempoStep
                    case 4: tuneStep
                    default: timeStep
                    }
                }.padding()
            }
            .navigationTitle(step == 0 ? "Welcome" : "Assessment \(step)/5")
        }
    }

    // MARK: 0 — two questions
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Two questions, then a five-minute assessment that doubles as your first session.").foregroundStyle(.secondary)
            Card(title: "What do you play?") {
                Picker("Instrument", selection: Bindable(profile).instrument) {
                    ForEach(Instrument.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.menu)
                if profile.instrument.micIsHard {
                    Footnote(text: "Piano / guitar: the mic can check one hand at a time with the pedal up, or you can tap answers. Two-handed checking is not something a phone mic can do honestly.")
                }
            }
            Card(title: "What do you want to practise?") {
                Picker("Goal", selection: Bindable(profile).goal) {
                    ForEach(PracticeGoal.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.inline).labelsHidden()
            }
            BigButton(title: "Start the assessment", icon: "arrow.right") { step = 1 }
        }
    }

    // MARK: 1 — sing back
    private var singBack: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sing it back").sectionTitle()
            Text("Four notes: 1 – 2 – 3 – 5 in C. Hear them, then sing them back (or tap them). Pass is 3 of 4 within a semitone. If this is hard, the plan starts with ear work in one key — that is the right place to start, not a failure.").foregroundStyle(.secondary)
            HStack {
                Button { app.synth.audition(midis: Assessment.singBackPhrase, gapSeconds: 0.7); try? app.synth.start() } label: { Label("Hear it", systemImage: "ear") }.buttonStyle(.bordered)
                Spacer()
                Toggle(isOn: $micOn) { Label("Listen to me", systemImage: "mic") }.toggleStyle(.button)
                    .onChange(of: micOn) { _, on in on ? startMic() : app.stopMic() }
            }
            if let micError { Text(micError).font(.footnote).foregroundStyle(.orange) }
            HStack { ForEach(0..<4, id: \.self) { i in Pill(text: i < sung.count ? midiName(sung[i], flats: false) : "·") } }
            TapKeyboard(flats: false) { m in if sung.count < 4 { sung.append(m) } }
            HStack {
                Button("Clear") { sung = [] }.buttonStyle(.bordered)
                Spacer()
                Button("Skip (tap later)") { result.singBackPassed = nil; next() }.buttonStyle(.bordered)
                Button("Continue") {
                    result.singBackPassed = Assessment.singBackPassed(sung: sung); next()
                }.buttonStyle(.borderedProminent).disabled(sung.count < 4)
            }
        }
    }
    private func startMic() {
        do {
            try app.startMic(kind: profile.instrument.inputKind, toleranceCents: 50, onNote: { m, _ in if sung.count < 4 { sung.append(m) } })
            micError = nil
        } catch { micError = error.localizedDescription; micOn = false }
    }

    // MARK: 2 — guide-tone cycle
    private var cycleChart: Chart { ChartLibrary.chart(id: "ex-251")!.transposed(by: cycleOfFourths[cycleKeyIndex]) }
    private var guideToneCycle: some View {
        let chart = cycleChart
        let tl = chart.timeline
        let targets = TargetEngine.targets(.guideTones, over: chart)
        return VStack(alignment: .leading, spacing: 16) {
            Text("Guide tones round the cycle").sectionTitle()
            Text("ii–V–I. Play or sing the 3rd and 7th of each chord, in \(chart.key.name). Clean in this key → next key. The furthest clean key is where your plan starts.").foregroundStyle(.secondary)
            HStack { ForEach(cycleOfFourths.prefix(12), id: \.self) { k in
                Circle().fill(result.guideToneCleanKeys.contains(k) ? Color.green : (k == cycleOfFourths[cycleKeyIndex] ? Color.accentColor : Color.secondary.opacity(0.2))).frame(width: 14, height: 14)
            } }
            if tl.indices.contains(cycleChordIndex) {
                let tc = tl[cycleChordIndex]
                Card {
                    Text(tc.chord.symbol(flats: chart.key.usesFlats)).font(.system(size: 40, weight: .bold))
                    HStack { ForEach(targets[cycleChordIndex], id: \.self) { t in
                        Pill(text: t.label, state: (cycleSession?.hits.contains(targets[cycleChordIndex].firstIndex(of: t) ?? -1) ?? false) ? .hit : .neutral) } }
                    Button { auditionChord(tc.chord) } label: { Label("Hear the chord", systemImage: "speaker.wave.2") }.buttonStyle(.bordered)
                }
            }
            Toggle(isOn: $micOn) { Label("Listen to me", systemImage: "mic") }.toggleStyle(.button)
                .onChange(of: micOn) { _, on in on ? startCycleMic() : app.stopMic() }
            TapKeyboard(flats: chart.key.usesFlats) { m in cycleNote(m) }
            HStack {
                Button("This key is not clean yet") { finishCycle() }.buttonStyle(.bordered)
                Spacer()
                Button("Skip") { finishCycle() }.buttonStyle(.bordered)
            }
        }
        .onAppear { startCycleKey() }
    }
    private func startCycleKey() {
        cycleChordIndex = 0
        cycleSession = ChordSession(targets: TargetEngine.targets(.guideTones, over: cycleChart)[0], ordered: false)
        auditionChord(cycleChart.timeline[0].chord)
    }
    private func auditionChord(_ c: Chord) {
        try? app.synth.start()
        for e in Accompaniment.auditionEvents(chord: c, targets: [], beats: 2, isBass: false) where e.voice != .melody {
            for m in e.midi { app.synth.audition(midi: m, seconds: 1.2, voice: e.voice, velocity: e.velocity) }
        }
    }
    private func startCycleMic() {
        do { try app.startMic(kind: profile.instrument.inputKind, toleranceCents: profile.instrument.inputKind.defaultToleranceCents, onNote: { m, _ in cycleNote(m) }); micError = nil }
        catch { micError = error.localizedDescription; micOn = false }
    }
    private func cycleNote(_ m: Int) {
        guard var s = cycleSession else { return }
        _ = s.grade(midi: m)
        cycleSession = s
        if s.complete {
            let tl = cycleChart.timeline
            if cycleChordIndex + 1 < tl.count, s.passed {
                cycleChordIndex += 1
                cycleSession = ChordSession(targets: TargetEngine.targets(.guideTones, over: cycleChart)[cycleChordIndex], ordered: false)
                auditionChord(tl[cycleChordIndex].chord)
            } else if s.passed {
                result.guideToneCleanKeys.append(cycleOfFourths[cycleKeyIndex])
                if cycleKeyIndex < 11 { cycleKeyIndex += 1; startCycleKey() } else { finishCycle() }
            } else { finishCycle() }
        }
    }
    private func finishCycle() { if micOn { micOn = false; app.stopMic() }; next() }

    // MARK: 3 — tempo
    private var tempoStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Tempo").sectionTitle()
            Text("The floor is 80 BPM. Each clean pass adds 4 BPM — in the plan, never during a take. Pick where you want to start; you can only go up by playing clean.").foregroundStyle(.secondary)
            Stepper("Start at \(cycleTempo) BPM", value: $cycleTempo, in: 60...160, step: 4)
            Footnote(text: "80 + 4 steps is a working rule from practitioner sources [I], not a measured threshold.")
            BigButton(title: "Continue", icon: "arrow.right") { result.startingTempo = cycleTempo; next() }
        }
    }

    // MARK: 4 — tune
    private var tuneStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("A tune").sectionTitle()
            Text("Name one standard you are working on, or take the blues in F. The plan runs one tune at a time.").foregroundStyle(.secondary)
            Picker("Tune", selection: $tuneChoice) {
                ForEach(ChartLibrary.standards + [ChartLibrary.chart(id: "ex-blues-basic")!, ChartLibrary.chart(id: "ex-blues-f")!], id: \.id) { Text($0.title).tag($0.id) }
            }.pickerStyle(.inline).labelsHidden()
            BigButton(title: "Continue", icon: "arrow.right") { result.firstTune = tuneChoice; next() }
        }
    }

    // MARK: 5 — time
    private var timeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Time").sectionTitle()
            Stepper("\(minutes) minutes a day", value: $minutes, in: 10...90, step: 5)
            Text(Assessment.template(minutesPerDay: minutes)).font(.subheadline).foregroundStyle(.secondary)
            Text("Practice days").font(.headline)
            HStack { ForEach(1...7, id: \.self) { d in
                Button(String(Planner.weekdayName(d).prefix(2))) { if days.contains(d) { days.remove(d) } else { days.insert(d) } }
                    .buttonStyle(.bordered).tint(days.contains(d) ? .accentColor : .secondary)
            } }
            Footnote(text: "One day stays a rest day. Fewer than six is fine.")
            Picker("Class day (kept light, nothing new)", selection: $classDay) {
                Text("None").tag(Int?.none)
                ForEach(1...7, id: \.self) { d in Text(Planner.weekdayName(d)).tag(Int?.some(d)) }
            }
            BigButton(title: "Build my plan", icon: "checkmark") { finish() }
        }
    }

    private func next() { step += 1 }
    private func finish() {
        result.minutesPerDay = minutes; result.practiceDays = days; result.classWeekday = classDay
        if days.count == 7 { result.practiceDays.remove(1) }
        profile.assessment = result
        profile.planner = Assessment.plannerInput(result, goal: profile.goal, instrument: profile.instrument)
        profile.rules = ProgressionRules()
        profile.reviewSchedule = .practitioner
        profile.lastReassessment = Date()
        profile.onboarded = true
        // first practice item: the starting concept over ii–V–I at the furthest clean key
        let item = PracticeItem(chartID: "ex-251", concept: profile.planner.currentConcept, tempo: result.startingTempo)
        var p = item.progress; p.keyIndex = result.startingKeyIndex; item.progress = p
        var m = item.matrix; for k in result.guideToneCleanKeys { m.record(key: k, tempo: result.startingTempo, clean: true) }; item.matrix = m
        ctx.insert(item)
        let tune = PracticeItem(chartID: result.firstTune ?? "ex-blues-basic", concept: .guideTones, tempo: result.startingTempo)
        ctx.insert(tune)
    }
}
