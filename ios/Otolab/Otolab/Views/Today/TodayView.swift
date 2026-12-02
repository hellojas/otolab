// TodayView.swift — the check-in gate, then today's blocks from the planner,
// re-routed by the check-in (full / light / listening only / stop). Streaks and
// minutes are shown as plain facts and never drive anything.

import SwiftUI
import SwiftData
import JazzCore

struct TodayView: View {
    @Bindable var profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ReviewItem.due) private var reviews: [ReviewItem]
    @Query(sort: \PracticeItem.createdAt) private var items: [PracticeItem]

    private var week: WeekSpine { Planner.makeWeek(profile.planner, rules: profile.rules) }
    private var todayPlan: PlannedDay? { week.days.first { $0.weekday == Calendar.current.component(.weekday, from: Date()) } }
    private var dueReviews: [ReviewItem] { reviews.filter { $0.state.status(on: Date()) != .scheduled } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let route = app.todayRoute { routed(route) } else { CheckInView(profile: profile) }
                if profile.reassessmentDue {
                    Card(title: "Re-assessment due") {
                        Text("It has been \(profile.rules.reassessWeeks) weeks. Re-run the five steps to re-baseline the starting key and tempo.")
                        NavigationLink("Re-assess") { OnboardingView(profile: profile) }.buttonStyle(.bordered)
                    }
                }
            }.padding()
        }
        .navigationTitle(Date().formatted(.dateTime.weekday(.wide).day().month()))
    }

    @ViewBuilder private func routed(_ route: SessionRoute) -> some View {
        Card {
            HStack {
                Label(levelTitle(route.level), systemImage: route.isRed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(route.isRed ? .orange : .green)
                Spacer()
                Text("\(app.playingMinutes) min played").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            ForEach(route.notes, id: \.self) { Text($0).font(.subheadline) }
            if route.noTempoIncrease { Footnote(text: "No tempo increase today.") }
            if route.noSinging { Footnote(text: "No sung drills today — tap answers.") }
            if !route.escalate.isEmpty { Button("Show the stop sign again") { app.pendingEscalation = route.escalate; app.escalationShown = true }.font(.footnote) }
        }
        if let day = todayPlan {
            Text(day.type.label.capitalized).sectionTitle()
            if route.level == .stop {
                Card { Text("No session today. Rest is part of the plan.") }
            } else {
                ForEach(day.blocks.filter { allowed($0, route) }) { block in blockCard(block, route: route) }
            }
        }
        if !dueReviews.isEmpty {
            Text("Due for review").sectionTitle()
            ForEach(dueReviews) { r in
                NavigationLink { PlayerScreen(profile: profile, chartID: r.chartID, concept: r.concept, keyShift: r.keyShift, loop: r.barRange, review: r) } label: {
                    HStack { Text(r.label); Spacer(); Pill(text: r.state.status(on: Date()) == .overdue ? "due" : "today", state: .due) }
                }.buttonStyle(.plain).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            Footnote(text: "Spaced review on the 1 · 3 · 7 · 14 · 30-day ladder — provisional [I], editable in Settings. A missed review is due, never failed.")
        }
        if !week.warnings.isEmpty { ForEach(week.warnings, id: \.self) { Footnote(text: $0) } }
    }

    private func allowed(_ b: PlannedBlock, _ r: SessionRoute) -> Bool {
        switch r.level {
        case .full: return true
        case .light: return b.kind != .concept || !b.singFirst
        case .listeningOnly: return b.kind == .ear || b.kind == .rest
        case .stop: return false
        }
    }
    private func levelTitle(_ l: SessionLevel) -> String {
        switch l { case .full: return "Good to go"; case .light: return "Light day"; case .listeningOnly: return "Listening only"; case .stop: return "Rest today" }
    }

    @ViewBuilder private func blockCard(_ b: PlannedBlock, route: SessionRoute) -> some View {
        let concept = b.conceptID.flatMap { Concept(rawValue: $0) } ?? .guideTones
        let item = items.first { $0.chartID == (b.itemID ?? "") && $0.concept == concept } ?? items.first { $0.chartID == (b.itemID ?? "") }
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(b.title).font(.headline)
                Spacer()
                Text("\(b.minutes) min").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            if !b.detail.isEmpty { Text(b.detail).font(.subheadline).foregroundStyle(.secondary) }
            if b.singFirst { Label("Sing it first — the play step unlocks after", systemImage: "mic").font(.footnote).foregroundStyle(route.noSinging ? .secondary : .blue) }
            if b.awayFromInstrument { Label("Away from the instrument", systemImage: "figure.walk").font(.footnote).foregroundStyle(.secondary) }
            if let id = b.itemID {
                NavigationLink { PlayerScreen(profile: profile, chartID: id, concept: concept, keyShift: nil, loop: nil, review: nil, item: item, singFirst: b.singFirst && !route.noSinging) } label: {
                    Label("Open", systemImage: "play.fill")
                }.buttonStyle(.borderedProminent)
            } else if b.kind == .ear {
                NavigationLink { EarDrillView(profile: profile) } label: { Label("Start", systemImage: "ear") }.buttonStyle(.borderedProminent)
            }
        }
    }
}

struct CheckInView: View {
    var profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @State private var c = CheckIn()
    var body: some View {
        Card(title: "Before you play — four quick questions") {
            Text("The answers route today's session. Nothing here is a score.").font(.subheadline).foregroundStyle(.secondary)
            Picker("Hands: any pain, numbness or tingling?", selection: $c.hands) { ForEach(HandsAnswer.allCases, id: \.self) { Text($0.label).tag($0) } }
            Picker("Voice", selection: $c.voice) { ForEach(VoiceAnswer.allCases, id: \.self) { Text($0.label).tag($0) } }
            Toggle("Ears: ringing, muffled or sore after last time?", isOn: $c.earsSymptoms)
            Toggle("Slept badly?", isOn: $c.sleptBadly)
            BigButton(title: "Check in", icon: "checkmark") { app.submitCheckIn(c, ctx: ctx) }
        }
        .pickerStyle(.menu)
    }
}

/// Ear block: functional scale degrees in one key — cadence, then a degree; tap the answer.
struct EarDrillView: View {
    var profile: Profile
    @Environment(AppModel.self) private var app
    @State private var key: Int = 0
    @State private var answer: Int? = nil
    @State private var feedback: String = ""
    @State private var score = (right: 0, total: 0)
    private let degrees = [0, 2, 4, 5, 7, 9, 11]
    var body: some View {
        VStack(spacing: 20) {
            Text("Key of \(pcName(key, flats: Key(tonic: key).usesFlats)) — hear the cadence, then one note. Which degree?").multilineTextAlignment(.center)
            Button { play() } label: { Label("Play", systemImage: "play.fill") }.buttonStyle(.borderedProminent)
            HStack { ForEach(Array(degrees.enumerated()), id: \.offset) { i, _ in
                Button("\(i + 1)") { check(i) }.buttonStyle(.bordered).disabled(answer == nil)
            } }
            Text(feedback).font(.headline)
            Text("\(score.right) / \(score.total)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Picker("Key", selection: $key) { ForEach(cycleOfFourths, id: \.self) { Text(pcName($0, flats: Key(tonic: $0).usesFlats)).tag($0) } }.pickerStyle(.menu)
            Spacer()
        }.padding().navigationTitle("Ear · scale degrees")
    }
    private func play() {
        try? app.synth.start()
        let cad = [Chord(key, "maj7"), Chord(key + 9, "m7"), Chord(key + 2, "m7"), Chord(key + 7, "7"), Chord(key, "maj7")]
        for (i, ch) in cad.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 * Double(i)) {
                for m in Accompaniment.compVoicing(ch) { app.synth.audition(midi: m, seconds: 0.5, voice: .comp, velocity: 0.5) }
            }
        }
        let d = degrees.randomElement()!
        answer = d
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { app.synth.audition(midi: 60 + mod12(key + d), seconds: 1.0, voice: .melody) }
        feedback = ""
    }
    private func check(_ i: Int) {
        guard let a = answer else { return }
        score.total += 1
        if degrees[i] == a { score.right += 1; feedback = "Yes — degree \(i + 1)." } else { feedback = "That was degree \(degrees.firstIndex(of: a)! + 1). Hear it again." }
        answer = nil
    }
}
