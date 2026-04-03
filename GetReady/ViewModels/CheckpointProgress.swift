import Foundation

/// Pure functions for computing progress through a checkpoint's time window.
/// No SwiftUI dependency — all functions are deterministic given a `now` date.
enum CheckpointProgress {

    /// Progress fraction in [0.0, 1.0].
    /// - Returns 0.0 if `now` is before `startTime`.
    /// - Returns 1.0 if `now` is at or after `startTime + durationMinutes`.
    static func fraction(for checkpoint: Checkpoint, at now: Date) -> Double {
        let total = Double(checkpoint.durationMinutes) * 60
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(checkpoint.startTime)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[startTime, startTime + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, at now: Date) -> Bool {
        let end = checkpoint.startTime.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
        return now >= checkpoint.startTime && now < end
    }

    /// Formats total seconds as `"M:SS"` (e.g. 155 → `"2:35"`).
    static func formatSeconds(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }

    /// Human-readable label: `"2:35 elapsed · 7:25 remaining"`.
    static func timeLabel(for checkpoint: Checkpoint, at now: Date) -> String {
        let totalSeconds = checkpoint.durationMinutes * 60
        let rawElapsed = Int(now.timeIntervalSince(checkpoint.startTime))
        let elapsed = max(0, min(totalSeconds, rawElapsed))
        let remaining = totalSeconds - elapsed
        return "\(formatSeconds(elapsed)) elapsed · \(formatSeconds(remaining)) remaining"
    }

    // MARK: - Effective-start overloads (for early completion cascade)

    /// Progress fraction using an overridden effective start time.
    static func fraction(for checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Double {
        let total = Double(checkpoint.durationMinutes) * 60
        guard total > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(effectiveStart)
        return max(0.0, min(1.0, elapsed / total))
    }

    /// True when `now` is within `[effectiveStart, effectiveStart + durationMinutes)`.
    static func isActive(_ checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> Bool {
        let end = effectiveStart.addingTimeInterval(Double(checkpoint.durationMinutes) * 60)
        return now >= effectiveStart && now < end
    }

    /// Human-readable label using an overridden effective start time.
    static func timeLabel(for checkpoint: Checkpoint, effectiveStart: Date, at now: Date) -> String {
        let totalSeconds = checkpoint.durationMinutes * 60
        let rawElapsed = Int(now.timeIntervalSince(effectiveStart))
        let elapsed = max(0, min(totalSeconds, rawElapsed))
        let remaining = totalSeconds - elapsed
        return "\(formatSeconds(elapsed)) elapsed · \(formatSeconds(remaining)) remaining"
    }
}
