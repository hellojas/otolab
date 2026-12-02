// ProgressHomeView.swift — the key matrix (12 keys × clean, clean tempo per
// key), tempo history, the transparent change log, reviews, and takes. Minutes
// and days are shown as facts with no colour and no "behind" state.

import SwiftUI
import SwiftData
import Charts
import JazzCore

struct ProgressHomeView: View {
    var profile: Profile
    @Query(sort: \PracticeItem.createdAt) private var items: [PracticeItem]
    @Query(sort: \ChangeLogRecord.date, order: .reverse) private var changes: [ChangeLogRecord]
    @Query(sort: \TakeRecord.date, order: .reverse) private var takes: [TakeRecord]
    @Query(sort: \SessionLog.date, order: .reverse) private var sessions: [SessionLog]
    @Query(sort: \ReviewItem.due) private var reviews: [ReviewItem]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Keys").sectionTitle()
                ForEach(items.filter { !$0.archived }) { it in KeyMatrixView(item: it, order: profile.rules.keyOrder) }
                Text("Change log").sectionTitle()
                if changes.isEmpty { Footnote(text: "No changes yet. Every key, tempo or concept change lands here with its trigger.") }
                ForEach(changes.prefix(30)) { c in
                    Card {
                        HStack { Text(c.item).font(.subheadline.bold()); Spacer(); Text(c.date, style: .date).font(.caption).foregroundStyle(.secondary) }
                        HStack { Text(c.leverRaw).font(.caption).padding(3).background(Color.secondary.opacity(0.15), in: Capsule()); Text(c.from).strikethrough().foregroundStyle(.secondary); Image(systemName: "arrow.right"); Text(c.to).bold() }
                        Text("\(c.triggerRaw) — \(c.why)").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Text("Reviews").sectionTitle()
                ReviewListView(reviews: reviews, profile: profile)
                Text("Takes").sectionTitle()
                if !takes.isEmpty {
                    Charts.Chart(takes.prefix(60).reversed(), id: \.date) { t in
                        PointMark(x: .value("Date", t.date), y: .value("BPM", t.tempo)).foregroundStyle(t.clean ? Color.green : Color.orange)
                    }.frame(height: 160)
                    Footnote(text: "Green: clean take at that tempo. Orange: not clean. Causes you logged: " + causeSummary)
                }
                Text("Sessions").sectionTitle()
                Card {
                    ForEach(sessions.prefix(14)) { s in
                        HStack { Text(s.date, style: .date); Spacer(); Text("\(s.minutes) min" + (s.singOnlyMinutes > 0 ? " · \(s.singOnlyMinutes) sung" : "")).monospacedDigit(); if s.isRed { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) } }.font(.subheadline)
                    }
                    Footnote(text: "Shown, never scored. A missed day is a rest day.")
                }
            }.padding()
        }.navigationTitle("Progress")
    }
    private var causeSummary: String {
        let c = takes.compactMap { $0.causeRaw.isEmpty ? nil : $0.causeRaw }
        let counts = Dictionary(grouping: c, by: { $0 }).mapValues(\.count).sorted { $0.value > $1.value }
        return counts.isEmpty ? "none yet" : counts.map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")
    }
}

struct KeyMatrixView: View {
    var item: PracticeItem
    var order: KeyOrder
    var body: some View {
        let m = item.matrix
        Card(title: item.title) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(order.keys, id: \.self) { k in
                    VStack(spacing: 2) {
                        Text(pcName(k, flats: Key(tonic: k).usesFlats)).font(.headline)
                        Text(m.cleanTempo[k].map { "\($0)" } ?? "·").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(m.clean.contains(k) ? Color.green.opacity(0.25) : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            HStack {
                Text("\(m.cleanCount)/12 clean · \(order.label)").font(.footnote).foregroundStyle(.secondary)
                Spacer()
                if let next = m.nextKey(order: order) { Text("next: \(pcName(next, flats: Key(tonic: next).usesFlats))").font(.footnote) }
            }
            if m.history.count > 1 {
                Charts.Chart(m.history.filter(\.clean), id: \.date) { r in
                    LineMark(x: .value("Date", r.date), y: .value("BPM", r.tempo)).foregroundStyle(by: .value("Key", pcName(r.key, flats: true)))
                }.frame(height: 110).chartLegend(.hidden)
            }
        }
    }
}

struct ReviewListView: View {
    var reviews: [ReviewItem]
    var profile: Profile
    @Environment(\.modelContext) private var ctx
    @State private var newLabel = ""
    @State private var newChart = "ex-251"
    var body: some View {
        Card {
            if reviews.isEmpty { Text("Nothing scheduled. Add a chunk — a phrase, a tune section, a concept in a key.").font(.footnote).foregroundStyle(.secondary) }
            ForEach(reviews) { r in
                HStack {
                    VStack(alignment: .leading) { Text(r.label); Text("step \(r.step + 1) · due \(r.due.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    let st = r.state.status(on: Date())
                    Pill(text: st == .scheduled ? "scheduled" : "due", state: st == .scheduled ? .neutral : .due)
                }
            }
            Divider()
            HStack {
                TextField("New chunk, e.g. Autumn Leaves bars 1–8", text: $newLabel)
                Picker("", selection: $newChart) { ForEach(ChartLibrary.all, id: \.id) { Text($0.title).tag($0.id) } }.labelsHidden()
                Button("Add") {
                    let due = profile.reviewSchedule.dates(from: Date()).first ?? Date()
                    ctx.insert(ReviewItem(label: newLabel.isEmpty ? "chunk" : newLabel, chartID: newChart, concept: .guideTones, keyShift: 0, range: nil, due: due)); newLabel = ""
                }.buttonStyle(.bordered)
            }
            Footnote(text: "Ladder: \(profile.reviewSchedule.intervalsDays.map(String.init).joined(separator: " · ")) days, max \(profile.reviewSchedule.maxIntervalDays) [I] provisional — edit in Settings.")
        }
    }
}
