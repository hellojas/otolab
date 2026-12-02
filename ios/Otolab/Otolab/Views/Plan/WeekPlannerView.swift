// WeekPlannerView.swift — the generated week, editable by swapping days, with
// the constraint checker underneath (rest day, light class day, one new
// concept, no tempo step on a red day). Performance-week toggle.

import SwiftUI
import SwiftData
import JazzCore

struct WeekPlannerView: View {
    @Bindable var profile: Profile
    @Environment(\.modelContext) private var ctx
    @Query(sort: \SessionLog.date, order: .reverse) private var sessions: [SessionLog]
    @State private var days: [PlannedDay] = []
    @State private var swapA: Int? = nil

    private var redWeekdays: Set<Int> {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -7, to: Date())!
        return Set(sessions.filter { $0.date >= start && $0.isRed }.map { cal.component(.weekday, from: $0.date) })
    }

    var body: some View {
        let week = Planner.makeWeek(profile.planner, rules: profile.rules)
        let shown = days.isEmpty ? week.days : days
        let violations = Planner.violations(shown, classWeekday: profile.planner.classWeekday, redWeekdays: redWeekdays)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: "This week's spine") {
                    Text("Concept: \(week.concept.title)").bold()
                    Text("Tune: \(ChartLibrary.chart(id: week.tuneID)?.title ?? week.tuneID)")
                    Text("Transcription: \(week.transcriptionPhrase)")
                    Text("Ear: \(week.earDrill)")
                    Toggle("Performance week (no new keys / concepts, tempo capped)", isOn: Binding(get: { profile.planner.performanceWeek }, set: { var p = profile.planner; p.performanceWeek = $0; profile.planner = p; days = [] }))
                }
                ForEach(shown) { d in dayCard(d) }
                if !violations.isEmpty {
                    Card(title: "Constraints") { ForEach(violations, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) } }
                } else { Label("Week satisfies all constraints", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(.green) }
                ForEach(week.warnings, id: \.self) { Footnote(text: $0) }
                HStack {
                    Button("Regenerate") { days = [] }.buttonStyle(.bordered)
                    Spacer()
                    Text(swapA == nil ? "Tap two days to swap them." : "Now tap the day to swap with \(Planner.weekdayName(swapA!)).").font(.footnote).foregroundStyle(.secondary)
                }
                Card(title: "Settings") {
                    Stepper("\(profile.planner.minutesPerDay) min/day", value: Binding(get: { profile.planner.minutesPerDay }, set: { var p = profile.planner; p.minutesPerDay = $0; profile.planner = p; days = [] }), in: 10...90, step: 5)
                    Picker("Class day", selection: Binding(get: { profile.planner.classWeekday }, set: { var p = profile.planner; p.classWeekday = $0; profile.planner = p; days = [] })) {
                        Text("None").tag(Int?.none); ForEach(1...7, id: \.self) { Text(Planner.weekdayName($0)).tag(Int?.some($0)) }
                    }
                    Picker("Rest day", selection: Binding(get: { profile.planner.restWeekday }, set: { var p = profile.planner; p.restWeekday = $0; profile.planner = p; days = [] })) {
                        ForEach(1...7, id: \.self) { Text(Planner.weekdayName($0)).tag($0) }
                    }
                    Picker("Concept this week", selection: Binding(get: { profile.planner.currentConcept }, set: { var p = profile.planner; p.currentConcept = $0; profile.planner = p; days = [] })) {
                        ForEach(Concept.spine, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Tune", selection: Binding(get: { profile.planner.tuneID }, set: { var p = profile.planner; p.tuneID = $0; profile.planner = p; days = [] })) {
                        ForEach(ChartLibrary.all, id: \.id) { Text($0.title).tag($0.id) }
                    }
                    TextField("Transcription phrase", text: Binding(get: { profile.planner.transcriptionPhrase }, set: { var p = profile.planner; p.transcriptionPhrase = $0; profile.planner = p }))
                }
            }.padding()
        }
        .navigationTitle("Plan")
    }

    private func dayCard(_ d: PlannedDay) -> some View {
        let isToday = d.weekday == Calendar.current.component(.weekday, from: Date())
        let red = redWeekdays.contains(d.weekday)
        return Button {
            if let a = swapA { days = Planner.swap(days.isEmpty ? Planner.makeWeek(profile.planner, rules: profile.rules).days : days, a, d.weekday); swapA = nil } else { swapA = d.weekday }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(Planner.weekdayName(d.weekday)).font(.headline)
                    if isToday { Text("today").font(.caption).padding(3).background(Color.accentColor.opacity(0.2), in: Capsule()) }
                    if red { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
                    Spacer()
                    Text(d.type.label).font(.caption).foregroundStyle(.secondary)
                    Text("\(d.totalMinutes) min").font(.caption.monospacedDigit())
                }
                ForEach(d.blocks) { b in
                    HStack { Text("•"); Text(b.title).font(.subheadline); if b.singFirst { Image(systemName: "mic").font(.caption2) }; Spacer(); Text("\(b.minutes)").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                }
                if d.introducesNewConcept { Text("new concept this week").font(.caption2).foregroundStyle(.blue) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(swapA == d.weekday ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
}
