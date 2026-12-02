// PlayerView.swift — chart grid (tap a bar, loop a section), target pills for
// the current chord, transport, mode switch, the controls panel, take summary,
// recovery and the progression offer. Hardware keyboard: space play/stop,
// ←/→ tempo −/+4, D/P/A modes, L loop current bar, F focus, M mic.

import SwiftUI
import SwiftData
import JazzCore

struct PlayerView: View {
    @Bindable var player: PlayerModel
    var profile: Profile
    var review: ReviewItem? = nil
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var showControls = false
    @State private var showReview = false
    @State private var recording = false
    @State private var recorder: TakeRecorder? = nil

    var body: some View {
        VStack(spacing: 0) {
            if !player.focusMode {
                header
                ChartGridView(player: player)
                    .padding(.horizontal)
            }
            Spacer(minLength: 8)
            currentChordPanel
            Spacer(minLength: 8)
            if !player.micOn, player.mode != .demo {
                TapKeyboard(flats: player.flats, highlight: []) { m in player.noteIn(midi: m, synth: app.synth) }.padding(.horizontal)
            }
            TransportBar(player: player, profile: profile, showControls: $showControls, recording: $recording, toggleRecord: toggleRecord)
        }
        .navigationTitle(player.chart.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { player.focusMode.toggle() } label: { Image(systemName: player.focusMode ? "rectangle.expand.vertical" : "rectangle.compress.vertical") }
                    .keyboardShortcut("f", modifiers: []).help("Focus mode")
                Button { showControls.toggle() } label: { Image(systemName: "slider.horizontal.3") }
            }
        }
        .sheet(isPresented: $showControls) { ControlsPanel(player: player, profile: profile).presentationDetents([.medium, .large]) }
        .sheet(isPresented: Binding(get: { player.takeResults != nil && !player.isPlaying }, set: { if !$0 { player.showRecovery = false; dismissTake() } })) {
            TakeSummaryView(player: player, profile: profile, review: review, onDone: dismissTake)
                .presentationDetents([.medium, .large])
        }
        .alert("Microphone", isPresented: Binding(get: { player.micError != nil }, set: { if !$0 { player.micError = nil } })) {
            Button("OK") { player.micError = nil }
        } message: { Text(player.micError ?? "") }
        .onDisappear { player.stop(app.synth); if player.micOn { app.stopMic() }; recorder?.stop() }
        .background { keyboardShortcuts }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Picker("Mode", selection: $player.mode) { ForEach(PlayerMode.allCases) { Text($0.title).tag($0) } }
                .pickerStyle(.segmented).disabled(player.isPlaying)
            Text("Generated synth backing").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal).padding(.top, 8)
    }

    private var currentChordPanel: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(player.currentChord.map { $0.chord.symbol(flats: player.flats) } ?? "—")
                    .font(.system(size: player.focusMode ? 72 : 48, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                VStack(alignment: .leading) {
                    Text(player.concept.title).font(.headline)
                    Text("\(player.keyName) · \(player.tempo) BPM · bar \(player.currentBar + 1)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
            }
            TargetPillsView(player: player)
            if player.transposition != .concert {
                Footnote(text: "Written for \(player.instrument.label) (\(player.transposition.label)); concert pitch in brackets.")
            }
            if player.mode == .practice, player.isPlaying {
                Text("Waiting for your note…").font(.footnote).foregroundStyle(.secondary)
            }
            if player.showTrace, let r = player.liveReading, player.micOn {
                Text("\(midiName(r.midi, flats: player.flats)) \(r.cents >= 0 ? "+" : "")\(r.cents)¢").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var keyboardShortcuts: some View {
        Group {
            Button("") { player.isPlaying ? player.stop(app.synth) : player.play(synth: app.synth) }.keyboardShortcut(.space, modifiers: [])
            Button("") { player.set(tempo: player.tempo + 4, synth: app.synth) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { player.set(tempo: player.tempo - 4, synth: app.synth) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { player.mode = .demo }.keyboardShortcut("d", modifiers: [])
            Button("") { player.mode = .practice }.keyboardShortcut("p", modifiers: [])
            Button("") { player.mode = .playAlong }.keyboardShortcut("a", modifiers: [])
            Button("") { player.loopOneBar() }.keyboardShortcut("l", modifiers: [])
        }.opacity(0).frame(width: 0, height: 0)
    }

    private func dismissTake() {
        player.recordTake(ctx: ctx, profile: profile, app: app)
        player.clearTake(ctx: ctx)
        if player.isPlaying { player.stop(app.synth) }
    }
    private func toggleRecord() {
        if recording { recorder?.stop(); app.mic?.recorder = nil; recording = false; return }
        let r = TakeRecorder(engine: app.synth.engine)
        do {
            try r.start(name: player.chart.title, micFormat: player.micOn ? app.mic?.inputFormat : nil)
            app.mic?.recorder = r; recorder = r; recording = true
        } catch { player.micError = "Could not start recording: \(error.localizedDescription)" }
    }
}

/// The form as a grid of bars. Tap = start here. Long-press = loop this bar. Section headers loop the section.
struct ChartGridView: View {
    @Bindable var player: PlayerModel
    var body: some View {
        let chart = player.playedChart
        let bars = chart.bars
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(chart.sectionRanges.enumerated()), id: \.offset) { _, s in
                    HStack {
                        Button { player.loopSection(s) } label: {
                            Label(s.name.isEmpty ? "Form" : s.name, systemImage: player.loop == s.first...s.last ? "repeat.circle.fill" : "repeat.circle")
                                .font(.caption.weight(.semibold))
                        }.buttonStyle(.plain)
                        Spacer()
                    }
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(s.first...s.last, id: \.self) { b in barCell(b, bars[b]) }
                    }
                }
            }
        }
        .frame(maxHeight: 260)
    }
    private func barCell(_ index: Int, _ bar: Bar) -> some View {
        let current = player.currentBar == index && player.isPlaying
        let inLoop = player.loop?.contains(index) ?? false
        let result = player.takeResults?.first { $0.bar == index }
        return Button { player.tapBar(index) } label: {
            VStack(spacing: 2) {
                Text(bar.chords.map { $0.chord.symbol(flats: player.flats) }.joined(separator: "  "))
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                Text("\(index + 1)").font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(current ? Color.accentColor.opacity(0.35) : inLoop ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(result.map { $0.passed ? Color.green : Color.orange } ?? (player.tapStartBar == index ? Color.accentColor : .clear), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture().onEnded { _ in player.toggleLoop(bars: index...index) })
        .accessibilityLabel("Bar \(index + 1): \(bar.chords.map { $0.chord.symbol(flats: player.flats) }.joined(separator: ", "))")
    }
}

/// Target pills for the current chord: written name, interval label, concert in brackets for transposers.
struct TargetPillsView: View {
    @Bindable var player: PlayerModel
    var body: some View {
        let s = player.sessions.indices.contains(player.currentChordIndex) ? player.sessions[player.currentChordIndex] : nil
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(player.currentTargets.enumerated()), id: \.offset) { i, t in
                    let hit = s?.hits.contains(i) ?? false
                    let isNext = player.concept.ordered && s?.nextIndex == i && !hit
                    VStack(spacing: 2) {
                        Pill(text: player.writtenPC(t.pitchClass), state: hit ? .hit : isNext ? .due : .neutral)
                        Text(t.label + (player.transposition != .concert ? " (\(pcName(t.pitchClass, flats: player.flats)))" : "")).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if let last = player.lastNote, last.result == .miss {
                    Pill(text: "heard \(player.written(last.midi))", state: .miss)
                }
            }.padding(.vertical, 4)
        }
    }
}

struct TransportBar: View {
    @Bindable var player: PlayerModel
    var profile: Profile
    @Binding var showControls: Bool
    @Binding var recording: Bool
    var toggleRecord: () -> Void
    @Environment(AppModel.self) private var app
    var body: some View {
        HStack(spacing: 14) {
            Button { player.isPlaying ? player.stop(app.synth) : player.play(synth: app.synth) } label: {
                Image(systemName: player.isPlaying ? "stop.fill" : "play.fill").font(.title).frame(width: 56, height: 56)
            }.buttonStyle(.borderedProminent).disabled(app.breakRequired)
            Button { player.auditionTargets(synth: app.synth) } label: { Image(systemName: "ear").font(.title2) }.buttonStyle(.bordered).help("Hear it again")
            Stepper("", value: Binding(get: { player.tempo }, set: { player.set(tempo: $0, synth: app.synth) }), in: 40...300, step: 4).labelsHidden()
            Text("\(player.tempo)").font(.title3.monospacedDigit()).frame(width: 44)
            Spacer()
            Button { toggleMic() } label: { Image(systemName: player.micOn ? "mic.fill" : "mic.slash").font(.title2) }
                .buttonStyle(.bordered).tint(player.micOn ? .green : .secondary).keyboardShortcut("m", modifiers: [])
                .help(profile.instrument.micIsHard ? "Mic: one hand, pedal up" : "Check my notes")
            Button(action: toggleRecord) { Image(systemName: recording ? "record.circle.fill" : "record.circle").font(.title2) }
                .buttonStyle(.bordered).tint(recording ? .red : .secondary)
        }
        .padding()
        .background(.bar)
    }
    private func toggleMic() {
        if player.micOn { app.stopMic(); player.micOn = false; return }
        let begin = {
            do {
                try app.startMic(kind: profile.instrument.inputKind, toleranceCents: player.toleranceCents,
                                 onNote: { m, _ in player.noteIn(midi: m, synth: app.synth) },
                                 onReading: { r in player.liveReading = r })
                player.micOn = true
                if app.audioSession.bluetoothLatencyWarning { player.micError = "Bluetooth headphones add 100–250 ms of latency. Fine for Practice mode (no clock); for Play along, wired headphones keep the grading honest." }
            } catch { player.micError = error.localizedDescription }
        }
        if AudioSessionManager.micPermissionGranted { begin() }
        else { AudioSessionManager.requestMicPermission { ok in if ok { begin() } else { player.micError = "Microphone access was declined. You can tap notes instead, or enable the mic in Settings." } } }
    }
}

struct ControlsPanel: View {
    @Bindable var player: PlayerModel
    var profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Concept") {
                    Picker("Concept", selection: Binding(get: { player.concept }, set: { player.set(concept: $0) })) {
                        ForEach(Concept.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Text(player.concept.blurb).font(.footnote).foregroundStyle(.secondary)
                }
                Section("Key") {
                    Picker("Key", selection: Binding(get: { player.keyShift }, set: { player.set(keyShift: $0) })) {
                        ForEach(0..<12, id: \.self) { k in Text(player.chart.transposed(by: k).key.name).tag(k) }
                    }.pickerStyle(.menu)
                    if let item = player.item {
                        Text("\(item.matrix.cleanCount) of 12 keys clean on this item").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Tempo & feel") {
                    Stepper("\(player.tempo) BPM", value: Binding(get: { player.tempo }, set: { player.set(tempo: $0, synth: app.synth) }), in: 40...300, step: 2)
                    Picker("Style", selection: $player.style) { ForEach(CompStyle.allCases, id: \.self) { Text($0.label).tag($0) } }
                    Toggle("Count-in", isOn: $player.countIn)
                    Toggle("Octave / fast work (20-min hand breaks)", isOn: Bindable(app).fastWork)
                }
                Section("Loop") {
                    if let l = player.loop { Text("Bars \(l.lowerBound + 1)–\(l.upperBound + 1)"); Button("Clear loop") { player.loop = nil } }
                    else { Text("Tap a bar to start there · long-press a bar or tap a section name to loop").font(.footnote).foregroundStyle(.secondary) }
                }
                Section("Mic") {
                    Stepper("Tolerance ±\(player.toleranceCents)¢", value: $player.toleranceCents, in: 15...70, step: 5)
                    Toggle("Show live pitch trace", isOn: $player.showTrace)
                    Text(profile.instrument.micIsHard ? "Piano / guitar: one hand, pedal up. The mic cannot grade two hands or a ringing sustain honestly." : "Monophonic: one note at a time.").font(.footnote).foregroundStyle(.secondary)
                    Text("Route: \(app.audioSession.output.rawValue) · ~\(Int(app.audioSession.outputLatencyMs)) ms").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
                Section { Text("Backing is generated on-device (simple synth piano, bass, click). No recorded sound packs in this version.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Controls")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Feedback AFTER the take, per bar. Then recovery (if failed) or the progression offer (if clean).
struct TakeSummaryView: View {
    @Bindable var player: PlayerModel
    var profile: Profile
    var review: ReviewItem?
    var onDone: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let results = player.takeResults {
                        HStack {
                            Label(player.takeClean ? "Clean take" : "\(results.filter(\.passed).count) of \(results.count) bars clean", systemImage: player.takeClean ? "checkmark.seal.fill" : "circle.lefthalf.filled")
                                .font(.title3.bold()).foregroundStyle(player.takeClean ? .green : .primary)
                            Spacer()
                            Text("\(player.keyName) · \(player.tempo) BPM").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                            ForEach(results) { r in
                                VStack(spacing: 2) {
                                    Text("bar \(r.bar + 1)").font(.caption2)
                                    Text("\(r.hits)/\(r.targets)").font(.headline.monospacedDigit())
                                    if !r.missedLabels.isEmpty { Text(r.missedLabels.joined(separator: " ")).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                                }.frame(maxWidth: .infinity).padding(6)
                                .background(r.passed ? Color.green.opacity(0.15) : Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        if let offer = player.offer { offerCard(offer) }
                        else if player.takeClean { Text("Logged. Two clean in a row offers the next step.").font(.footnote).foregroundStyle(.secondary) }
                        if player.showRecovery { recovery }
                        if let review { reviewRow(review) }
                    }
                }.padding()
            }
            .navigationTitle("Take")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { onDone(); dismiss() } } }
            .onAppear { if player.offer == nil, player.takeResults != nil { player.recordTake(ctx: ctx, profile: profile, app: app) } }
        }
    }

    private func offerCard(_ o: ProgressionOffer) -> some View {
        Card(title: "One change offered") {
            HStack { Text(o.from).strikethrough().foregroundStyle(.secondary); Image(systemName: "arrow.right"); Text(o.to).bold() }
            Text(o.why).font(.footnote).foregroundStyle(.secondary)
            HStack {
                Button("Not yet") { player.decline(offer: o, ctx: ctx) }.buttonStyle(.bordered)
                Button(o.lever == .hold ? "OK" : "Accept") { player.accept(offer: o, ctx: ctx, profile: profile, app: app, synth: app.synth) }.buttonStyle(.borderedProminent)
            }
            Footnote(text: "Only one variable changes at a time. Every change is in the log with its trigger.")
        }
    }
    private var recovery: some View {
        Card(title: "Not clean — next move") {
            Text("In this order, stop at the first that works:").font(.footnote).foregroundStyle(.secondary)
            ForEach(RecoveryStep.allCases) { s in
                Button { player.recover(s, synth: app.synth, ctx: ctx); player.recordTake(ctx: ctx, profile: profile, app: app); dismiss(); onDone() } label: { Label(s.rawValue, systemImage: s.icon).frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.bordered).disabled(s == .sing && (app.todayRoute?.noSinging ?? false))
            }
            Picker("What got in the way?", selection: $player.cause) {
                Text("—").tag(FailCause?.none)
                ForEach(FailCause.allCases) { Text($0.rawValue).tag(FailCause?.some($0)) }
            }
        }
    }
    private func reviewRow(_ r: ReviewItem) -> some View {
        Card(title: "Review") {
            Text("Mark this review:")
            HStack {
                Button("Still solid") { reviewed(r, pass: true) }.buttonStyle(.borderedProminent)
                Button("Shaky") { reviewed(r, pass: false) }.buttonStyle(.bordered)
            }
        }
    }
    private func reviewed(_ r: ReviewItem, pass: Bool) {
        let s = profile.reviewSchedule
        let n = pass ? s.nextDue(afterPassing: r.step, on: Date()) : s.nextDue(afterFailing: r.step, on: Date())
        r.step = n.step; r.due = n.due; r.lastReviewed = Date()
        onDone(); dismiss()
    }
}

/// Practice tab home: the items under way, plus any chart × concept.
struct PracticeHomeView: View {
    var profile: Profile
    @Environment(\.modelContext) private var ctx
    @Query(sort: \PracticeItem.createdAt) private var items: [PracticeItem]
    @Query private var saved: [SavedChart]
    @State private var pickChart = "ex-251"
    @State private var pickConcept: Concept = .guideTones
    var body: some View {
        List {
            Section("Under way") {
                ForEach(items.filter { !$0.archived }) { it in
                    NavigationLink { PlayerScreen(profile: profile, chartID: it.chartID, concept: it.concept, item: it) } label: {
                        VStack(alignment: .leading) {
                            Text(it.title)
                            Text("\(it.matrix.cleanCount)/12 keys · \(it.progress.tempo) BPM · streak \(it.progress.cleanStreak)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }.onDelete { idx in idx.map { items.filter { !$0.archived }[$0] }.forEach { $0.archived = true } }
            }
            Section("Start something") {
                Picker("Chart", selection: $pickChart) {
                    ForEach(ChartLibrary.all, id: \.id) { Text($0.title).tag($0.id) }
                    ForEach(saved) { Text($0.title + " (imported)").tag($0.chartID) }
                }
                Picker("Concept", selection: $pickConcept) { ForEach(Concept.allCases, id: \.self) { Text($0.title).tag($0) } }
                Button("Add to my items") {
                    ctx.insert(PracticeItem(chartID: pickChart, concept: pickConcept, tempo: profile.assessment.startingTempo))
                }
                NavigationLink("Just open it") { PlayerScreen(profile: profile, chartID: pickChart, concept: pickConcept) }
            }
            Section { Text("The concept ladder: " + Concept.spine.map(\.title).joined(separator: " → ")).font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("Practice")
    }
}
