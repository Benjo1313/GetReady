import Testing
import Foundation
import SwiftData
@testable import GetReady

@Suite("CheckpointProgress")
struct CheckpointProgressTests {

    // MARK: - Helpers

    private func makeCheckpoint(startTime: Date, durationMinutes: Int) -> Checkpoint {
        Checkpoint(name: "Test", startTime: startTime, durationMinutes: durationMinutes)
    }

    // MARK: - fraction(for:at:)

    @Test("fraction is 0.0 at exact start time")
    func fractionZeroAtStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        #expect(CheckpointProgress.fraction(for: cp, at: start) == 0.0)
    }

    @Test("fraction is 0.5 at midpoint")
    func fractionHalfAtMidpoint() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let mid = start.addingTimeInterval(5 * 60)
        #expect(CheckpointProgress.fraction(for: cp, at: mid) == 0.5)
    }

    @Test("fraction is 1.0 at end time")
    func fractionOneAtEnd() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let end = start.addingTimeInterval(10 * 60)
        #expect(CheckpointProgress.fraction(for: cp, at: end) == 1.0)
    }

    @Test("fraction clamps to 0.0 before start")
    func fractionClampedBeforeStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let before = start.addingTimeInterval(-60)
        #expect(CheckpointProgress.fraction(for: cp, at: before) == 0.0)
    }

    @Test("fraction clamps to 1.0 after end")
    func fractionClampedAfterEnd() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let after = start.addingTimeInterval(15 * 60)
        #expect(CheckpointProgress.fraction(for: cp, at: after) == 1.0)
    }

    @Test("fraction is proportional at quarter mark")
    func fractionQuarterMark() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 20)
        let quarter = start.addingTimeInterval(5 * 60)
        #expect(abs(CheckpointProgress.fraction(for: cp, at: quarter) - 0.25) < 0.001)
    }

    // MARK: - isActive(_:at:)

    @Test("isActive is true within the window")
    func isActiveInsideWindow() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let mid = start.addingTimeInterval(5 * 60)
        #expect(CheckpointProgress.isActive(cp, at: mid) == true)
    }

    @Test("isActive is true at exact start time")
    func isActiveAtExactStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        #expect(CheckpointProgress.isActive(cp, at: start) == true)
    }

    @Test("isActive is false at exact end time (open interval)")
    func isActiveAtExactEnd() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let end = start.addingTimeInterval(10 * 60)
        #expect(CheckpointProgress.isActive(cp, at: end) == false)
    }

    @Test("isActive is false before start")
    func isActiveBeforeStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let before = start.addingTimeInterval(-1)
        #expect(CheckpointProgress.isActive(cp, at: before) == false)
    }

    @Test("isActive is false after end")
    func isActiveAfterEnd() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let after = start.addingTimeInterval(20 * 60)
        #expect(CheckpointProgress.isActive(cp, at: after) == false)
    }

    // MARK: - formatSeconds(_:)

    @Test("formatSeconds produces M:SS for whole minutes")
    func formatSecondsWholeMinutes() {
        #expect(CheckpointProgress.formatSeconds(600) == "10:00")
    }

    @Test("formatSeconds produces M:SS with seconds")
    func formatSecondsWithSeconds() {
        #expect(CheckpointProgress.formatSeconds(155) == "2:35")
    }

    @Test("formatSeconds pads seconds with leading zero")
    func formatSecondsPadsSeconds() {
        #expect(CheckpointProgress.formatSeconds(65) == "1:05")
    }

    @Test("formatSeconds returns 0:00 for zero")
    func formatSecondsZero() {
        #expect(CheckpointProgress.formatSeconds(0) == "0:00")
    }

    @Test("formatSeconds returns 0:05 for 5 seconds")
    func formatSecondsFiveSeconds() {
        #expect(CheckpointProgress.formatSeconds(5) == "0:05")
    }

    // MARK: - remaining(for:at:)

    @Test("remaining returns whole minutes left before the scheduled end")
    func remainingShowsMinutesLeft() {
        let start = Date(timeIntervalSince1970: 3_600)
        let cp = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval(60)
        #expect(CheckpointProgress.remaining(for: cp, at: now) == "29 min left")
    }

    @Test("remaining returns under one minute copy near deadline")
    func remainingShowsLessThanOneMinute() {
        let start = Date(timeIntervalSince1970: 3_600)
        let cp = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval((30 * 60) - 30)
        #expect(CheckpointProgress.remaining(for: cp, at: now) == "< 1 min left")
    }

    @Test("remaining returns empty string once checkpoint is past due")
    func remainingEmptyWhenPastDue() {
        let start = Date(timeIntervalSince1970: 3_600)
        let cp = makeCheckpoint(startTime: start, durationMinutes: 30)
        let now = start.addingTimeInterval((30 * 60) + 1)
        #expect(CheckpointProgress.remaining(for: cp, at: now) == "")
    }

    // MARK: - dueTime(for:)

    @Test("dueTime uses the scheduled end time")
    func dueTimeUsesScheduledEnd() {
        let start = Date(timeIntervalSince1970: 3_600)
        let cp = makeCheckpoint(startTime: start, durationMinutes: 30)
        let scheduledEnd = start.addingTimeInterval(30 * 60)
        #expect(CheckpointProgress.dueTime(for: cp) == "Due \(scheduledEnd.formatted(date: .omitted, time: .shortened))")
    }

    // MARK: - timeRange(for:effectiveStart:)

    @Test("timeRange uses the scheduled window when there is no early start")
    func timeRangeUsesScheduledWindow() {
        let start = Date(timeIntervalSince1970: 3_600)
        let cp = makeCheckpoint(startTime: start, durationMinutes: 30)
        let scheduledEnd = start.addingTimeInterval(30 * 60)
        let expected = "\(start.formatted(date: .omitted, time: .shortened)) - \(scheduledEnd.formatted(date: .omitted, time: .shortened))"

        #expect(CheckpointProgress.timeRange(for: cp, effectiveStart: start) == expected)
    }

    @Test("timeRange keeps the scheduled end when effectiveStart is early")
    func timeRangeKeepsScheduledEndForEarlyStart() {
        let scheduledStart = Date(timeIntervalSince1970: 3_600)
        let earlyStart = scheduledStart.addingTimeInterval(-(6 * 60))
        let cp = makeCheckpoint(startTime: scheduledStart, durationMinutes: 15)
        let scheduledEnd = scheduledStart.addingTimeInterval(15 * 60)
        let expected = "\(earlyStart.formatted(date: .omitted, time: .shortened)) - \(scheduledEnd.formatted(date: .omitted, time: .shortened))"

        #expect(CheckpointProgress.timeRange(for: cp, effectiveStart: earlyStart) == expected)
    }

    // MARK: - fraction(for:effectiveStart:at:)

    @Test("fraction with effectiveStart is 0.0 at effectiveStart")
    func fractionEffectiveStartZeroAtStart() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        #expect(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: early) == 0.0)
    }

    @Test("fraction with effectiveStart uses scheduled end as denominator")
    func fractionEffectiveStartUsesScheduledEndWindow() {
        let scheduled = Date(timeIntervalSince1970: 3_600)
        let early = scheduled.addingTimeInterval(-5 * 60)
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let now = early.addingTimeInterval(5 * 60)
        #expect(abs(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: now) - (1.0 / 3.0)) < 0.001)
    }

    @Test("fraction with effectiveStart reaches 1.0 at scheduled end")
    func fractionEffectiveStartOneAtScheduledEnd() {
        let scheduled = Date(timeIntervalSince1970: 3_600)
        let early = scheduled.addingTimeInterval(-5 * 60)
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let scheduledEnd = scheduled.addingTimeInterval(10 * 60)
        #expect(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: scheduledEnd) == 1.0)
    }

    @Test("fraction with effectiveStart clamps to 0.0 before effectiveStart")
    func fractionEffectiveStartClampedBefore() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let before = early.addingTimeInterval(-60)
        #expect(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: before) == 0.0)
    }

    // MARK: - isActive(_:effectiveStart:at:)

    @Test("isActive with effectiveStart is true at effectiveStart before scheduled time")
    func isActiveEffectiveStartTrueBeforeScheduled() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        #expect(CheckpointProgress.isActive(cp, effectiveStart: early, at: early) == true)
    }

    @Test("isActive with effectiveStart is false before effectiveStart")
    func isActiveEffectiveStartFalseBeforeEffective() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let before = early.addingTimeInterval(-1)
        #expect(CheckpointProgress.isActive(cp, effectiveStart: early, at: before) == false)
    }

}
