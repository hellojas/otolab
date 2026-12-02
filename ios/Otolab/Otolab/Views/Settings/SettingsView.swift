// SettingsView.swift — every threshold the app uses, with its evidence label,
// editable. Instrument, display, mic, volume cap, review ladder, sync note.

import SwiftUI
import SwiftData
import JazzCore

struct SettingsView: View {
    @Bindable var profile: Profile
    @Environment(AppModel.self) private var app
    var body: some View {
        Form {
            Section("Instrument") {
                Picker("Instrument", selection: Bindable(profile).instrument) { ForEach(Instrument.allCases) { Text($0.label).tag($0) } }
                Text("Transposition: \(profile.instrument.transposition.label)").font(.footnote).foregroundStyle(.secondary)
                Toggle("Show live pitch trace while playing", isOn: $profile.showPitchTrace)
                Text("Off by default: a moving trace pulls attention off the music. Feedback comes after the take.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Progression rules") {
                ruleRow("Clean takes in a row to move on", value: Binding(get: { profile.rules.cleanRepsToAdvance }, set: { var r = profile.rules; r.cleanRepsToAdvance = $0; profile.rules = r }), range: 1...5, e: .single)
                ruleRow("Tempo step (BPM)", value: Binding(get: { profile.rules.tempoStepBPM }, set: { var r = profile.rules; r.tempoStepBPM = $0; profile.rules = r }), range: 2...8, e: .single)
                ruleRow("Keys clean to unlock the next concept", value: Binding(get: { profile.rules.keysCleanToUnlockNext }, set: { var r = profile.rules; r.keysCleanToUnlockNext = $0; profile.rules = r }), range: 1...12, e: .single)
                ruleRow("New keys per concept per day", value: Binding(get: { profile.rules.maxNewKeysPerDay }, set: { var r = profile.rules; r.maxNewKeysPerDay = $0; profile.rules = r }), range: 1...3, e: .inferred)
                ruleRow("Re-assess every (weeks)", value: Binding(get: { profile.rules.reassessWeeks }, set: { var r = profile.rules; r.reassessWeeks = $0; profile.rules = r }), range: 4...8, e: .inferred)
                Picker("Key order", selection: Binding(get: { profile.rules.keyOrder }, set: { var r = profile.rules; r.keyOrder = $0; profile.rules = r })) { ForEach(KeyOrder.allCases, id: \.self) { Text($0.label).tag($0) } }
                Text("[V] verified across sources · [S] single source · [I] inferred / adapted from another field. Minutes and streaks never feed these rules.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Spaced review ladder (days) [I]") {
                let s = profile.reviewSchedule
                ForEach(s.intervalsDays.indices, id: \.self) { i in
                    Stepper("Review \(i + 1): \(s.intervalsDays[i]) d", value: Binding(get: { profile.reviewSchedule.intervalsDays[i] }, set: { var r = profile.reviewSchedule; r.intervalsDays[i] = $0; profile.reviewSchedule = r }), in: 1...60)
                }
                Stepper("Never longer than \(s.maxIntervalDays) d", value: Binding(get: { profile.reviewSchedule.maxIntervalDays }, set: { var r = profile.reviewSchedule; r.maxIntervalDays = $0; profile.reviewSchedule = r }), in: 14...60)
                Button("Reset to 1 · 3 · 7 · 14 · 30") { profile.reviewSchedule = .practitioner }
                Text("Adapted from verbal-memory spaced repetition; not validated for motor skills. A missed review is due, never failed.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Hearing") {
                HStack { Text("Volume cap"); Slider(value: $profile.volumeCap, in: 0.3...0.8, step: 0.05); Text("\(Int(profile.volumeCap * 100))%") }
                Text("Default ≤60 % [V, WHO]. Current output volume: \(Int(app.audioSession.outputVolume * 100))%. Headphone reminder at \(SafetyGate.headphoneWarningMinutes) min [S]. NIOSH: 85 dB(A) for 8 h, halving per +3 dB.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Hands & voice") {
                Text("Hand break every \(SafetyGate.handBreakMinutes) min (\(SafetyGate.handBreakFastWorkMinutes) in fast / octave work). Voice: \(SafetyGate.voiceCapMinutes) min then \(SafetyGate.voiceBreakMinutes) off [S]. Session ceiling \(SafetyGate.sessionCapMinutes) min [S]. Pain, numbness, tingling, or hoarseness beyond two weeks route the day to listening only and show the stop sign — general information, not a diagnosis.").font(.footnote)
            }
            Section("Data") {
                #if ICLOUD_SYNC
                Text("iCloud sync is on: this device's items, takes and plan sync through your private CloudKit database.")
                #else
                Text("Data stays on this device. To sync iPhone ↔ iPad, enable the iCloud capability in Xcode and the ICLOUD_SYNC flag (see ios/README.md).").font(.footnote).foregroundStyle(.secondary)
                #endif
                Text("Takes recorded: \(TakeRecorder.listTakes().count) (Files › Otolab › Takes)").font(.footnote).foregroundStyle(.secondary)
                NavigationLink("Re-run onboarding / assessment") { OnboardingView(profile: profile) }
            }
            Section("About") {
                Text("Otolab is a personal practice tool. Backing is generated on-device and says so. It never diagnoses, never shames a missed day, and changes one thing at a time — and tells you why.").font(.footnote)
            }
        }
        .navigationTitle("Settings")
    }
    private func ruleRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, e: Evidence) -> some View {
        HStack { Stepper("\(title): \(value.wrappedValue)", value: value, in: range); EvidenceTag(e: e) }
    }
}
