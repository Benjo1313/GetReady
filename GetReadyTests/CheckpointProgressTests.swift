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

    // MARK: - timeLabel(for:at:)

    @Test("timeLabel shows zero elapsed at start")
    func timeLabelAtStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let label = CheckpointProgress.timeLabel(for: cp, at: start)
        #expect(label == "0:00 elapsed · 10:00 remaining")
    }

    @Test("timeLabel shows correct elapsed and remaining at midpoint")
    func timeLabelAtMidpoint() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let mid = start.addingTimeInterval(5 * 60)
        let label = CheckpointProgress.timeLabel(for: cp, at: mid)
        #expect(label == "5:00 elapsed · 5:00 remaining")
    }

    @Test("timeLabel shows full duration elapsed at end")
    func timeLabelAtEnd() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 10)
        let end = start.addingTimeInterval(10 * 60)
        let label = CheckpointProgress.timeLabel(for: cp, at: end)
        #expect(label == "10:00 elapsed · 0:00 remaining")
    }

    @Test("timeLabel clamps before start to all-remaining")
    func timeLabelBeforeStart() {
        let start = Date()
        let cp = makeCheckpoint(startTime: start, durationMinutes: 5)
        let before = start.addingTimeInterval(-60)
        let label = CheckpointProgress.timeLabel(for: cp, at: before)
        #expect(label == "0:00 elapsed · 5:00 remaining")
    }

    // MARK: - fraction(for:effectiveStart:at:)

    @Test("fraction with effectiveStart is 0.0 at effectiveStart")
    func fractionEffectiveStartZeroAtStart() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        #expect(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: early) == 0.0)
    }

    @Test("fraction with effectiveStart is 0.5 at midpoint from effectiveStart")
    func fractionEffectiveStartHalfAtMidpoint() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let mid = early.addingTimeInterval(5 * 60)
        #expect(CheckpointProgress.fraction(for: cp, effectiveStart: early, at: mid) == 0.5)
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

    // MARK: - timeLabel(for:effectiveStart:at:)

    @Test("timeLabel with effectiveStart uses effectiveStart as baseline")
    func timeLabelEffectiveStartUsesEffectiveStart() {
        let scheduled = Date().addingTimeInterval(5 * 60)
        let early = Date()
        let cp = makeCheckpoint(startTime: scheduled, durationMinutes: 10)
        let threeMinsIn = early.addingTimeInterval(3 * 60)
        let label = CheckpointProgress.timeLabel(for: cp, effectiveStart: early, at: threeMinsIn)
        #expect(label == "3:00 elapsed · 7:00 remaining")
    }
}
