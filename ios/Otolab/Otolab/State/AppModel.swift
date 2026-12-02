// AppModel.swift — app-wide state: the active profile, today's check-in route,
// the session clock and its break prompts, import handoff, and the audio stack.
// Minutes and streaks are never fed into adaptation: they are displayed, that
// is all (PRD must-not).

import Foundation
import SwiftUI
import SwiftData
import JazzCore

@Observable
final class AppModel {
    // audio stack (shared by the player and the assessment)
    let audioSession = AudioSessionManager()
    let synth = SynthEngine()
    private(set) var mic: MicAnalyzer?

    // today
    var todayRoute: SessionRoute? = nil
    var todayLog: SessionLog? = nil
    var escalationShown = false
    var pendingEscalation: [String] = []

    // session clock
    private(set) var sessionStart: Date? = nil
    private(set) var playingMinutes: Int = 0          // minutes with the transport running
    private(set) var singOnlyMinutes: Int = 0
    private(set) var headphoneMinutes: Int = 0
    var fastWork = false                               // user toggle in the player ("octave / fast work")
    var breakPrompts: [String] = []
    private var lastBreakMinute = -1
    private var ticker: Timer?

    // imports
    var pendingImports: [Chart] = []
    var importError: String? = nil
    var selectedTab: Tab = .today

    enum Tab: String, CaseIterable, Identifiable {
        case today, practice, plan, progress, library, settings
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var icon: String {
            switch self {
            case .today: return "sun.max"; case .practice: return "music.quarternote.3"; case .plan: return "calendar"
            case .progress: return "chart.bar"; case .library: return "books.vertical"; case .settings: return "gearshape"
            }
        }
    }

    init() {
        try? audioSession.configurePlayback()
        audioSession.onInterruption = { [weak self] in self?.synth.stop() }
        audioSession.onRouteChange = { [weak self] in
            guard let self else { return }
            // speaker + open mic = feedback; close the mic when headphones come off
            if !self.audioSession.micAllowedByRoute, self.mic?.running == true { self.stopMic() }
        }
    }

    // MARK: profile helpers

    static func profile(in ctx: ModelContext) -> Profile {
        if let p = try? ctx.fetch(FetchDescriptor<Profile>()).first { return p }
        let p = Profile(); ctx.insert(p); return p
    }

    // MARK: check-in → route

    func submitCheckIn(_ c: CheckIn, ctx: ModelContext) {
        let route = SafetyGate.route(c)
        todayRoute = route
        let log = SessionLog()
        log.checkIn = c; log.levelRaw = route.level.rawValue
        ctx.insert(log)
        todayLog = log
        if !route.escalate.isEmpty { pendingEscalation = route.escalate; escalationShown = true }
        startSessionClock()
    }

    func loadToday(ctx: ModelContext) {
        guard todayLog == nil else { return }
        let start = Calendar.current.startOfDay(for: Date())
        let d = FetchDescriptor<SessionLog>(predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        if let log = try? ctx.fetch(d).first {
            todayLog = log; todayRoute = SafetyGate.route(log.checkIn)
            playingMinutes = log.minutes; singOnlyMinutes = log.singOnlyMinutes; headphoneMinutes = log.headphoneMinutes
        }
    }

    var checkedInToday: Bool { todayRoute != nil }
    var redDay: Bool { todayRoute?.isRed ?? false }

    // MARK: session clock

    private func startSessionClock() {
        sessionStart = Date()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
    }
    private func tick() {
        if synth.isPlaying || mic?.running == true {
            playingMinutes += 1
            if audioSession.isHeadphones { headphoneMinutes += 1 }
            if singOnly { singOnlyMinutes += 1 }
            todayLog?.minutes = playingMinutes; todayLog?.singOnlyMinutes = singOnlyMinutes; todayLog?.headphoneMinutes = headphoneMinutes
            let due = SafetyGate.breakDue(elapsedMinutes: playingMinutes, fastWork: fastWork, headphones: audioSession.isHeadphones, singingMinutes: singOnlyMinutes)
            if !due.isEmpty, lastBreakMinute != playingMinutes {
                lastBreakMinute = playingMinutes
                breakPrompts = due
                if due.contains(where: { $0.hasPrefix("Session") }) { synth.stop() }
            }
        }
    }
    var singOnly = false   // "away from the instrument" mode: sing-only minutes are counted separately
    var breakRequired: Bool { breakPrompts.contains { $0.hasPrefix("Voice") || $0.hasPrefix("Session") } }
    func acknowledgeBreak() { breakPrompts = [] }

    // MARK: mic

    func startMic(kind: InputKind, toleranceCents: Int, onNote: @escaping (Int, PitchReading) -> Void, onReading: ((PitchReading?) -> Void)? = nil) throws {
        try audioSession.configurePlayAndRecord()
        guard audioSession.micAllowedByRoute else {
            try? audioSession.configurePlayback()
            throw MicError.speakerRoute
        }
        if mic == nil { mic = MicAnalyzer(engine: synth.engine, kind: kind, toleranceCents: toleranceCents) }
        else { mic?.configure(kind: kind, toleranceCents: toleranceCents) }
        mic?.onNote = onNote; mic?.onReading = onReading
        synth.stopEngine()            // the input node must exist before the engine starts
        try synth.start()
        try mic?.start()
    }
    func stopMic() {
        mic?.stop()
        synth.stopEngine()
        try? audioSession.configurePlayback()
        try? synth.start()
    }
    enum MicError: LocalizedError {
        case speakerRoute
        var errorDescription: String? { "Plug in headphones to check your notes. On the speaker the mic would hear the backing, so it stays closed." }
    }

    // MARK: imports

    func handleIncoming(url: URL, context: ModelContext) {
        if url.scheme == "irealb" || url.scheme == "irealbook" {
            let charts = IRealParser.charts(from: url.absoluteString)
            if charts.isEmpty { importError = "That iReal link had no chords I could read." } else { pendingImports = charts; selectedTab = .library }
            return
        }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { importError = "Could not read \(url.lastPathComponent)."; return }
        importFile(data: data, name: url.lastPathComponent)
    }
    func importFile(data: Data, name: String) {
        let lower = name.lowercased()
        var charts: [Chart] = []
        if lower.hasSuffix(".html") || lower.hasSuffix(".htm") || lower.hasSuffix(".txt") {
            charts = IRealParser.charts(from: String(decoding: data, as: UTF8.self))
        } else if lower.hasSuffix(".musicxml") || lower.hasSuffix(".xml") {
            if let c = MusicXMLImporter.chart(from: data, title: (name as NSString).deletingPathExtension) { charts = [c] }
        } else if lower.hasSuffix(".mxl") {
            importError = "Compressed .mxl is not supported yet — export uncompressed MusicXML (.musicxml) instead."
            return
        } else {
            charts = IRealParser.charts(from: String(decoding: data, as: UTF8.self))
        }
        if charts.isEmpty { importError = "No chord changes found in \(name)." } else { pendingImports = charts; selectedTab = .library }
    }
}
