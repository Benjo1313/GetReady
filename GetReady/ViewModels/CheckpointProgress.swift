import Foundation

/// Pure functions for computing progress through a checkpoint's time window.
/// No SwiftUI dependency — all functions are deterministic given a `now` date.
enum CheckpointProgress {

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
