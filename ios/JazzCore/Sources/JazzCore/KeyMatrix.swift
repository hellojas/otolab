// KeyMatrix.swift — the missing visualisation: per tune/concept, 12 keys ×
// clean / not-yet, the clean tempo per key, and tempo history. Keys completed
// is the primary progression metric for a concept.

import Foundation

public struct TempoRecord: Codable, Hashable, Sendable {
    public var date: Date
    public var key: PitchClass
    public var tempo: Int
    public var clean: Bool
    public init(date: Date = Date(), key: PitchClass, tempo: Int, clean: Bool) { self.date = date; self.key = key; self.tempo = tempo; self.clean = clean }
}

public struct KeyMatrix: Codable, Hashable, Sendable {
    public var clean: Set<PitchClass> = []
    public var cleanTempo: [PitchClass: Int] = [:]
    public var history: [TempoRecord] = []
    public init() {}

    public var cleanCount: Int { clean.count }
    public mutating func record(key: PitchClass, tempo: Int, clean ok: Bool, on date: Date = Date()) {
        history.append(TempoRecord(date: date, key: mod12(key), tempo: tempo, clean: ok))
        if ok {
            clean.insert(mod12(key))
            cleanTempo[mod12(key)] = max(cleanTempo[mod12(key)] ?? 0, tempo)
        }
    }
    /// Next key not yet clean in the given order (nil when all 12 are).
    public func nextKey(order: KeyOrder) -> PitchClass? { order.keys.first { !clean.contains($0) } }
    /// Tempo over time for one key.
    public func tempoSeries(key: PitchClass) -> [(Date, Int)] { history.filter { $0.key == key && $0.clean }.map { ($0.date, $0.tempo) } }
}
