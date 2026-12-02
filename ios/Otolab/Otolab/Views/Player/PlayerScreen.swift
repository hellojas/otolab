// PlayerScreen.swift — builds a PlayerModel for a chart/concept and hosts the
// PlayerView; handles the sing-first gate and review completion.

import SwiftUI
import SwiftData
import JazzCore

struct PlayerScreen: View {
    var profile: Profile
    var chartID: String
    var concept: Concept
    var keyShift: Int? = nil
    var loop: ClosedRange<Int>? = nil
    var review: ReviewItem? = nil
    var item: PracticeItem? = nil
    var singFirst: Bool = false
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query private var saved: [SavedChart]
    @State private var player: PlayerModel? = nil

    var body: some View {
        Group {
            if let player { PlayerView(player: player, profile: profile, review: review) }
            else { ProgressView().onAppear(perform: build) }
        }
    }
    private func build() {
        let chart = ChartLibrary.chart(id: chartID) ?? saved.first { $0.chartID == chartID }?.chart ?? ChartLibrary.chart(id: "ex-251")!
        let p = PlayerModel(chart: chart, concept: concept, tempo: item?.progress.tempo ?? profile.assessment.startingTempo, instrument: profile.instrument)
        p.item = item
        if let k = keyShift { p.set(keyShift: k) }
        else if let item { p.set(keyShift: profile.rules.keyOrder.keys[item.progress.keyIndex % 12] - chart.key.tonic) }
        if let loop { p.toggleLoop(bars: loop) }
        p.showTrace = profile.showPitchTrace
        if singFirst { p.sungFirst = false; p.mode = .demo }
        p.toleranceCents = profile.instrument.inputKind.defaultToleranceCents
        player = p
    }
}
