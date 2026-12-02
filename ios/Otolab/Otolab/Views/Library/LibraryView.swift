// LibraryView.swift — exercises, standards (chords only, authored here), and
// imports: iReal Pro links / HTML playlist exports and MusicXML, via the Files
// picker, paste, or opening a file in the app. Imports are labelled by source.

import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import JazzCore

struct LibraryView: View {
    var profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query(sort: \SavedChart.importedAt, order: .reverse) private var saved: [SavedChart]
    @State private var showPicker = false
    @State private var pasted = ""
    @State private var showPaste = false

    var body: some View {
        List {
            Section("Exercises") { ForEach(ChartLibrary.exercises, id: \.id) { row($0) } }
            Section("Standards (changes only)") { ForEach(ChartLibrary.standards, id: \.id) { row($0) } }
            Section("Imported") {
                if saved.isEmpty { Text("Nothing imported yet.").foregroundStyle(.secondary) }
                ForEach(saved) { s in if let c = s.chart { row(c, source: s.source) } }
                    .onDelete { idx in idx.map { saved[$0] }.forEach { ctx.delete($0) } }
            }
            Section("Import") {
                Button { showPicker = true } label: { Label("Open a file (iReal HTML export, MusicXML)", systemImage: "folder") }
                Button { showPaste = true } label: { Label("Paste an iReal link or chord changes", systemImage: "doc.on.clipboard") }
                Text("iReal Pro: share a song or playlist → Export → HTML, then open it here, or tap an irealb:// link. MusicXML: chord symbols only; melody is ignored in this version. No iReal Pro content is bundled.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Library")
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.html, .xml, .plainText, UTType(filenameExtension: "musicxml") ?? .xml, .data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first { app.handleIncoming(url: u, context: ctx) }
        }
        .sheet(isPresented: $showPaste) {
            NavigationStack {
                VStack(alignment: .leading) {
                    TextEditor(text: $pasted).frame(minHeight: 160).border(Color.secondary.opacity(0.3))
                    Footnote(text: "Either an irealb:// / irealbook:// link, or bars separated by | with chords separated by spaces, e.g. Dm7 G7 | Cmaj7 | Cmaj7 |")
                    Spacer()
                }.padding()
                .navigationTitle("Paste")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showPaste = false } }
                    ToolbarItem(placement: .confirmationAction) { Button("Import") { importPasted(); showPaste = false } }
                }
            }
        }
    }

    private func importPasted() {
        let ireal = IRealParser.charts(from: pasted)
        if !ireal.isEmpty { app.pendingImports = ireal; return }
        if let c = Chart.fromText(pasted, title: "Pasted changes") { app.pendingImports = [c] } else { app.importError = "Could not read those changes." }
    }

    private func row(_ c: Chart, source: String? = nil) -> some View {
        NavigationLink { PlayerScreen(profile: profile, chartID: c.id, concept: .guideTones) } label: {
            VStack(alignment: .leading) {
                Text(c.title)
                Text("\(c.key.name) · \(c.barCount) bars · \(c.style.label) · \(c.tempo) BPM" + (source.map { " · \($0)" } ?? "")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ImportSheet: View {
    var charts: [Chart]
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    var body: some View {
        NavigationStack {
            List(charts, id: \.id, selection: $selected) { c in
                VStack(alignment: .leading) {
                    Text(c.title).bold()
                    Text("\(c.composer) · \(c.key.name) · \(c.barCount) bars · \(c.source)").font(.caption).foregroundStyle(.secondary)
                    Text(c.bars.prefix(4).map { $0.chords.map { $0.chord.symbol(flats: c.key.usesFlats) }.joined(separator: " ") }.joined(separator: " | ") + (c.barCount > 4 ? " | …" : "")).font(.caption2.monospaced()).lineLimit(1)
                }
            }
            .environment(\.editMode, .constant(.active))
            .onAppear { selected = Set(charts.map(\.id)) }
            .navigationTitle("Import \(selected.count) of \(charts.count)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { app.pendingImports = []; dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        for c in charts where selected.contains(c.id) { ctx.insert(SavedChart(c)) }
                        app.pendingImports = []; dismiss()
                    }
                }
            }
        }
    }
}
