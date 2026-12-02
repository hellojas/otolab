// RootView.swift — adaptive shell. Regular width (iPad, landscape): sidebar +
// detail. Compact (iPhone, iPad split view): tabs. Onboarding runs first; the
// escalation screen and the break prompt are full sheets that must be read.

import SwiftUI
import SwiftData
import JazzCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Environment(\.horizontalSizeClass) private var hSize
    @Query private var profiles: [Profile]
    @State private var showImport = false

    var body: some View {
        Group {
            if let p = profiles.first, p.onboarded {
                shell(profile: p)
            } else {
                OnboardingView(profile: profiles.first ?? AppModel.profile(in: ctx))
            }
        }
        .onAppear { app.loadToday(ctx: ctx) }
        .sheet(isPresented: Bindable(app).escalationShown) { EscalationView(flags: app.pendingEscalation) }
        .sheet(isPresented: Binding(get: { !app.breakPrompts.isEmpty }, set: { if !$0 { app.acknowledgeBreak() } })) {
            BreakView(prompts: app.breakPrompts, required: app.breakRequired)
        }
        .sheet(isPresented: Binding(get: { !app.pendingImports.isEmpty }, set: { if !$0 { app.pendingImports = [] } })) {
            ImportSheet(charts: app.pendingImports)
        }
        .alert("Import", isPresented: Binding(get: { app.importError != nil }, set: { if !$0 { app.importError = nil } })) {
            Button("OK") { app.importError = nil }
        } message: { Text(app.importError ?? "") }
    }

    @ViewBuilder private func shell(profile: Profile) -> some View {
        if hSize == .regular {
            NavigationSplitView {
                List(AppModel.Tab.allCases, selection: Binding<AppModel.Tab?>(get: { app.selectedTab }, set: { if let t = $0 { app.selectedTab = t } })) { t in
                    Label(t.title, systemImage: t.icon).tag(t)
                }
                .navigationTitle("Otolab")
                .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            } detail: {
                NavigationStack { destination(app.selectedTab, profile: profile) }
            }
        } else {
            TabView(selection: Bindable(app).selectedTab) {
                ForEach(AppModel.Tab.allCases) { t in
                    NavigationStack { destination(t, profile: profile) }
                        .tabItem { Label(t.title, systemImage: t.icon) }
                        .tag(t)
                }
            }
        }
    }

    @ViewBuilder private func destination(_ t: AppModel.Tab, profile: Profile) -> some View {
        switch t {
        case .today: TodayView(profile: profile)
        case .practice: PracticeHomeView(profile: profile)
        case .plan: WeekPlannerView(profile: profile)
        case .progress: ProgressHomeView(profile: profile)
        case .library: LibraryView(profile: profile)
        case .settings: SettingsView(profile: profile)
        }
    }
}

/// Red flags open this; it is a screen, not a toast. General information, not a diagnosis.
struct EscalationView: View {
    var flags: [String]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Stop sign", systemImage: "exclamationmark.octagon.fill").font(.title.bold()).foregroundStyle(.red)
                    ForEach(flags, id: \.self) { f in
                        Text(f).padding().frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Text("Today's session has been routed to listening and ear work. This app gives general information only and does not diagnose — a hand therapist, laryngologist or audiologist does.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationTitle("Before you play")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("I've read this") { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}

struct BreakView: View {
    var prompts: [String]
    var required: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Label(required ? "Break required" : "Break time", systemImage: "cup.and.saucer.fill").font(.title.bold())
                ForEach(prompts, id: \.self) { Text($0) }
                Spacer()
                Footnote(text: "Hands: 20–60 min depending on intensity · Ears: 60/60 rule · Voice: 90 min then 10 off · Session: 90 min ceiling. Thresholds are in Settings with their evidence labels.")
            }.padding()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(required ? "Taking the break" : "OK") { dismiss() } } }
        }
    }
}
