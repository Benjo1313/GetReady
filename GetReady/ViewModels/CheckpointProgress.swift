import Foundation

/// Pure functions for computing progress through a checkpoint's time window.
/// No SwiftUI dependency — all functions are deterministic given a `now` date.

enum CheckpointProgress {
    enum RecoveryStatus: Equatable, Sendable {
        case onTrack
        case slightlyBehind
        case behind
        case tooLate
    }

    struct RecoverySuggestion: Equatable, Sendable {
        let status: RecoveryStatus
        let minutesBehind: Int
        let estimatedArrival: Date
        let skippedTasks: [String]
        let keepTasks: [String]
        let message: String
    }

    private static func scheduledEnd(for checkpoint: Checkpoint) -> Date {
        checkpoint.startTime.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
    }

    /// Progress fraction in [0.0, 1.0].
    /// - Returns 0.0 if `now` is before `startTime`.
    /// - Returns 1.0 if `now` is at or after `startTime + durationMinutes`.
    static func fraction(for checkpoint: Checkpoint, at now: Date) -> Double {
        let total = scheduledEnd(for: checkpoint).timeIntervalSince(checkpoint.startTime)
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(checkpoint.startTime)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[startTime, startTime + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, at now: Date) -> Bool {
        let end = scheduledEnd(for: checkpoint)
        return now >= checkpoint.startTime && now < end
    }

    /// Formats total seconds as `"M:SS"` (e.g. 155 → `"2:35"`).
    static func formatSeconds(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }

    /// Human-readable label: `"29 min left"`, `"< 1 min left"`, or `""` when past due.
    static func remaining(for checkpoint: Checkpoint, at now: Date) -> String {
        let remainingSeconds = Int(scheduledEnd(for: checkpoint).timeIntervalSince(now))
        guard remainingSeconds > 0 else { return "" }
        if remainingSeconds < 60 { return "< 1 min left" }
        return "\(remainingSeconds / 60) min left"
    }

    /// Human-readable due-time label using the scheduled end.
    static func dueTime(for checkpoint: Checkpoint) -> String {
        "Due \(scheduledEnd(for: checkpoint).formatted(date: .omitted, time: .shortened))"
    }

    static func recoverySuggestion(
        for checkpoints: [Checkpoint],
        at now: Date,
        deadline: Date
    ) -> RecoverySuggestion {
        let remaining = checkpoints
            .filter { !$0.isCompleted }
            .sorted { $0.startTime < $1.startTime }

        guard let current = remaining.first else {
            return RecoverySuggestion(
                status: .onTrack,
                minutesBehind: 0,
                estimatedArrival: deadline,
                skippedTasks: [],
                keepTasks: [],
                message: "All done — enjoy your event!"
            )
        }

        let remainingDurationMinutes = remaining.reduce(0) { $0 + $1.durationMinutes }
        let plannedArrival = now.addingTimeInterval(Double(remainingDurationMinutes) * 60)
        let plannedOverrunSeconds = max(0, plannedArrival.timeIntervalSince(deadline))
        let minutesBehind = ceilMinutes(plannedOverrunSeconds)

        let skipCandidate = skipCandidate(from: remaining, at: now, overrunSeconds: plannedOverrunSeconds, deadline: deadline)
        let skippedTasks = skipCandidate.map { [$0.name] } ?? []
        let keepTasks = remaining
            .filter { checkpoint in
                skipCandidate?.id != checkpoint.id
            }
            .map(\.name)

        let estimatedArrival: Date
        if let skipCandidate {
            let skippedDuration = Double(skipCandidate.durationMinutes) * 60
            estimatedArrival = plannedArrival.addingTimeInterval(-skippedDuration)
        } else {
            estimatedArrival = plannedArrival
        }

        let status: RecoveryStatus
        if plannedOverrunSeconds <= 0 {
            status = .onTrack
        } else if estimatedArrival <= deadline || plannedOverrunSeconds <= 5 * 60 {
            status = .slightlyBehind
        } else if plannedOverrunSeconds > 30 * 60 {
            status = .tooLate
        } else {
            status = .behind
        }

        var message: String
        switch status {
        case .onTrack:
            message = "You're on track."
        case .slightlyBehind:
            message = "You're a little behind, but still close."
        case .behind:
            message = "You're \(formatMinutes(minutesBehind)) behind."
        case .tooLate:
            message = "You're \(formatMinutes(minutesBehind)) behind. Consider changing the plan."
        }

        if let skipCandidate {
            message += " Skip \"\(skipCandidate.name)\" and keep \(readableList(keepTasks))."
        } else if status != .onTrack {
            message += " Keep \(readableList(keepTasks))."
        }

        return RecoverySuggestion(
            status: status,
            minutesBehind: minutesBehind,
            estimatedArrival: estimatedArrival,
            skippedTasks: skippedTasks,
            keepTasks: keepTasks,
            message: message
        )
    }

    private static func skipCandidate(
        from checkpoints: [Checkpoint],
        at now: Date,
        overrunSeconds: TimeInterval,
        deadline: Date
    ) -> Checkpoint? {
        guard overrunSeconds > 0 else { return nil }

        let totalDurationMinutes = checkpoints.reduce(0) { $0 + $1.durationMinutes }
        let plannedArrival = now.addingTimeInterval(Double(totalDurationMinutes) * 60)

        return checkpoints
            .filter { !$0.isNonSkippableRecoveryTask }
            .sorted { $0.durationMinutes < $1.durationMinutes }
            .first { checkpoint in
                let arrivalAfterSkip = plannedArrival.addingTimeInterval(-Double(checkpoint.durationMinutes) * 60)
                return arrivalAfterSkip <= deadline || TimeInterval(checkpoint.durationMinutes * 60) >= overrunSeconds
            }
    }

    private static func ceilMinutes(_ seconds: TimeInterval) -> Int {
        guard seconds > 0 else { return 0 }
        return Int((seconds + 59).rounded(.down) / 60)
    }

    private static func formatMinutes(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    private static func readableList(_ items: [String]) -> String {
        switch items.count {
        case 0:
            return "the remaining tasks"
        case 1:
            return "\"\(items[0])\""
        case 2:
            return "\"\(items[0])\" and \"\(items[1])\""
        default:
            let last = items.last ?? "tasks"
            let first = items.dropLast().map { "\"\($0)\"" }.joined(separator: ", ")
            return "\(first), and \"\(last)\""
        }
    }

    /// Human-readable start-end range using the effective start and fixed scheduled end.
    static func timeRange(for checkpoint: Checkpoint, effectiveStart: Date) -> String {
        let start = effectiveStart.formatted(date: .omitted, time: .shortened)
        let end = scheduledEnd(for: checkpoint).formatted(date: .omitted, time: .shortened)
        return "\(start) - \(end)"
    }

    // MARK: - Effective-start overloads (for early completion cascade)

    /// Progress fraction using an overridden effective start time.
    static func fraction(for checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Double {
        let total = scheduledEnd(for: checkpoint).timeIntervalSince(effectiveStart)
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(effectiveStart)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[effectiveStart, effectiveStart + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Bool {
        let end = effectiveStart.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
        return now >= effectiveStart && now < end
    }
}

private extension Checkpoint {
    var isNonSkippableRecoveryTask: Bool {
        let lower = name.lowercased()
        let nonSkippableWords = [
            "travel",
            "leave",
            "depart",
            "airport",
            "security",
            "gate",
            "check in",
            "drop bags",
            "arrival"
        ]
        return nonSkippableWords.contains { lower.contains($0) }
    }
}
