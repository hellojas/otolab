// Components.swift — small shared views.

import SwiftUI
import JazzCore

struct Card<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline) }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Evidence label next to a threshold: [V] verified / [S] single source / [I] inferred.
struct EvidenceTag: View {
    var e: Evidence
    var body: some View {
        Text(e.label).font(.caption2.monospaced()).padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color.secondary.opacity(0.15), in: Capsule())
            .help(e == .verified ? "Verified across sources" : e == .single ? "Single source" : "Inferred / adapted from another field")
    }
}

struct Pill: View {
    var text: String
    var state: PillState = .neutral
    enum PillState { case neutral, hit, miss, due }
    var body: some View {
        Text(text)
            .font(.title3.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(bg, in: Capsule())
            .foregroundStyle(state == .neutral ? .primary : .white)
            .animation(.snappy(duration: 0.15), value: state == .hit)
    }
    var bg: Color {
        switch state { case .neutral: return Color.secondary.opacity(0.18); case .hit: return .green; case .miss: return .orange; case .due: return .blue }
    }
}

/// One octave of tappable keys (concert pitch), for instruments the mic cannot
/// hear well and for "tap the answer" ear work. Octave fixed around C4.
struct TapKeyboard: View {
    var flats: Bool
    var highlight: Set<PitchClass> = []
    var onTap: (Int) -> Void
    private let whites: [Int] = [0, 2, 4, 5, 7, 9, 11]
    private let blacks: [Int: Int] = [0: 1, 1: 3, 3: 6, 4: 8, 5: 10]   // index of white → black pc to its right
    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 7
            ZStack(alignment: .topLeading) {
                HStack(spacing: 2) {
                    ForEach(whites, id: \.self) { pc in
                        key(pc: pc, black: false).frame(width: w - 2, height: g.size.height)
                    }
                }
                ForEach(Array(blacks.keys.sorted()), id: \.self) { i in
                    key(pc: blacks[i]!, black: true)
                        .frame(width: w * 0.62, height: g.size.height * 0.6)
                        .offset(x: w * CGFloat(i) + w * 0.69)
                }
            }
        }
        .frame(height: 120)
        .accessibilityLabel("Tap keyboard")
    }
    private func key(pc: Int, black: Bool) -> some View {
        Button { onTap(60 + pc) } label: {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(black ? Color.black.opacity(0.85) : Color.white)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.4)))
                .overlay(alignment: .bottom) {
                    Text(pcName(pc, flats: flats)).font(.caption2).foregroundStyle(black ? .white : .black).padding(.bottom, 4)
                }
                .overlay { if highlight.contains(pc) { RoundedRectangle(cornerRadius: 6).fill(Color.blue.opacity(0.35)) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pcName(pc, flats: flats))
    }
}

struct BigButton: View {
    var title: String; var icon: String; var tint: Color = .accentColor; var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent).tint(tint)
    }
}

struct Footnote: View {
    var text: String
    var body: some View { Text(text).font(.footnote).foregroundStyle(.secondary) }
}

extension View {
    func sectionTitle() -> some View { font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading) }
}

/// JazzCore also exports a `Section`; keep the SwiftUI one in type positions.
typealias Section = SwiftUI.Section
