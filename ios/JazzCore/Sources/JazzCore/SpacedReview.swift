// SpacedReview.swift — review scheduling by chunk (a 2–4 bar phrase, a concept
// in a key, a tune section). Practitioner schedule 1 → 3 → 7 → 14 → 30 days;
// a missed review shows as DUE, never failed, and never resets to zero unless
// the user chooses. These intervals are an adaptation of verbal-memory SRS,
// not a jazz-validated rule — the app labels them [I] and lets the user edit them.

import Foundation

public struct ReviewSchedule: Codable, Hashable, Sendable {
    /// Days between reviews, by review number. Provisional, user-overridable.
    public var intervalsDays: [Int]
    /// Never leave an item longer than this many days (Sostenuto's cap).
    public var maxIntervalDays: Int

    public static let practitioner = ReviewSchedule(intervalsDays: [1, 3, 7, 14, 30], maxIntervalDays: 60)
    public init(intervalsDays: [Int], maxIntervalDays: Int = 60) { self.intervalsDays = intervalsDays; self.maxIntervalDays = maxIntervalDays }

    /// Review dates after `learnedOn` for the whole ladder.
    public func dates(from learnedOn: Date, calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        var cursor = learnedOn
        for d in intervalsDays {
            cursor = calendar.date(byAdding: .day, value: d, to: cursor) ?? cursor
            out.append(cursor)
        }
        return out
    }

    /// The next due date after a review passed at ladder position `step` (0-based).
    public func nextDue(afterPassing step: Int, on date: Date, calendar: Calendar = .current) -> (due: Date, step: Int) {
        let next = min(step + 1, intervalsDays.count - 1)
        let days = min(intervalsDays[next], maxIntervalDays)
        return (calendar.date(byAdding: .day, value: days, to: date) ?? date, next)
    }

    /// A bad review shrinks the interval proportionally rather than resetting
    /// (mature items keep more of their progress).
    public func nextDue(afterFailing step: Int, on date: Date, calendar: Calendar = .current) -> (due: Date, step: Int) {
        let back = max(0, step - 1)
        let days = max(1, intervalsDays[back] / 2)
        return (calendar.date(byAdding: .day, value: days, to: date) ?? date, back)
    }
}

public enum ReviewStatus: String, Sendable { case scheduled, due, overdue }

public struct ReviewItemState: Codable, Hashable, Sendable {
    public var step: Int
    public var due: Date
    public init(step: Int, due: Date) { self.step = step; self.due = due }

    public func status(on date: Date, calendar: Calendar = .current) -> ReviewStatus {
        if calendar.isDate(due, inSameDayAs: date) { return .due }
        return due < date ? .overdue : .scheduled
    }
}
