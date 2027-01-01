import XCTest
@testable import StepCore

final class RoundTests: XCTestCase {
    private func round(_ notes: [Note], zones: [Zone] = [], level: Level = .normal, camera: Bool = false, toll: Double = 1) -> (Round, () -> [String]) {
        let r = Round(chart: Chart(notes: notes, zones: zones, length: 60), rules: .init(level: level, camera: camera, toll: toll))
        var log: [String] = []
        r.report = { log.append("\($0)") }
        return (r, { log })
    }
    private func run(_ r: Round, _ from: Double, _ to: Double, down: [Bool] = [false, false]) {
        var t = from
        while t <= to { r.update(t, down: down); t += 1.0 / 60 }
    }

    func testJudgesByTheDistanceToTheBeat() {
        let (r, _) = round((1...4).map { Note(time: Double($0), foot: .left) })
        for (i, off) in [0.02, -0.09, 0.15, 0.4].enumerated() {
            let at = Double(i + 1) + off
            r.update(at)
            r.press(.left, at: at)
        }
        run(r, 4.4, 5.5)
        XCTAssertEqual(r.counts, [1, 1, 1, 1])
        XCTAssertEqual(r.combo, 0)
        XCTAssertEqual(r.longest, 3)
    }
    func testTheWrongFootDoesNotUseUpTheTile() {
        let (r, log) = round([Note(time: 1, foot: .left)])
        r.update(1)
        XCTAssertFalse(r.press(.right, at: 1))
        XCTAssertTrue(r.press(.left, at: 1.01))
        XCTAssertEqual(r.counts, [1, 0, 0, 0])
        XCTAssertTrue(log().contains { $0.hasPrefix("stray") && $0.contains("true") })
    }
    func testBothFeetNeedBothFeet() {
        let pair = [Note(time: 1, foot: .left, pair: true), Note(time: 1, foot: .right, pair: true)]
        let (r, _) = round(pair)
        r.update(1)
        r.press(.left, at: 1)
        r.press(.right, at: 1.03)
        XCTAssertEqual(r.counts, [2, 0, 0, 0])
        let (one, _) = round(pair)
        one.update(1)
        one.press(.left, at: 1)
        run(one, 1, 2)
        XCTAssertEqual(one.counts, [1, 0, 0, 1])
    }
    func testAHoldPaysOnlyWhenHeldWhileTheOtherFootSteps() {
        let notes = [Note(time: 1, foot: .right, length: 2), Note(time: 2, foot: .left)]
        let (r, log) = round(notes)
        r.update(1)
        r.press(.right, at: 1)
        run(r, 1, 2, down: [false, true])
        r.press(.left, at: 2)
        run(r, 2, 3.5, down: [false, true])
        XCTAssertTrue(log().contains { $0.hasPrefix("held") })
        XCTAssertEqual(r.combo, 2)
        let (early, lost) = round(notes)
        early.update(1)
        early.press(.right, at: 1)
        run(early, 1, 1.5, down: [false, true])
        run(early, 1.5, 2)
        XCTAssertTrue(lost().contains { $0.hasPrefix("letGo") })
        XCTAssertEqual(early.combo, 0)
        XCTAssertLessThan(early.score, r.score)
    }
    func testFeverDoublesThePoints() {
        let (r, log) = round((1...60).map { Note(time: Double($0) * 0.5, foot: $0 % 2 == 0 ? .left : .right) })
        for n in r.chart.notes {
            r.update(n.time)
            r.press(n.foot, at: n.time)
        }
        XCTAssertTrue(log().contains("fever(true)"))
        XCTAssertTrue(log().contains("fever(false)"))
        XCTAssertTrue(r.fullCombo)
        XCTAssertEqual(r.stars, 3)
        XCTAssertGreaterThan(r.score, 60 * 100 * 2)
    }
    func testFreezeAndShuffle() {
        let (still, a) = round([Note(time: 9, foot: .left)], zones: [Zone(kind: .freeze, from: 1, to: 3)])
        run(still, 0, 4)
        XCTAssertTrue(a().contains("froze"))
        XCTAssertEqual(still.score, 250)
        let (moved, b) = round([Note(time: 9, foot: .left)], zones: [Zone(kind: .freeze, from: 1, to: 3)])
        run(moved, 0, 2)
        moved.press(.left, at: 2)
        run(moved, 2, 4)
        XCTAssertTrue(b().contains("moved"))
        XCTAssertEqual(moved.score, 0)
        let (fast, c) = round([Note(time: 9, foot: .left)], zones: [Zone(kind: .shuffle, from: 1, to: 3)])
        var t = 0.0
        while t < 4 {
            fast.update(t)
            if t > 1, t < 3, Int(t * 60) % 10 == 0 { fast.press(.left, at: t) }
            t += 1.0 / 60
        }
        XCTAssertTrue(c().contains("shuffled(true)"))
    }
    private func many(_ n: Int) -> [Note] { (1...n).map { Note(time: Double($0) * 0.5, foot: $0 % 2 == 0 ? .left : .right) } }
    private func allowed(_ level: Level, camera: Bool = false, toll: Double = 1) -> Int {
        let (r, log) = round(many(60), level: level, camera: camera, toll: toll)
        run(r, 0, 40)
        XCTAssertTrue(r.failed)
        XCTAssertEqual(r.energy, 0)
        XCTAssertEqual(r.stars, 0)
        XCTAssertEqual(log().filter { $0 == "failed" }.count, 1)
        return r.counts[3]
    }
    func testMissesDrainTheEnergyFasterOnHarderLevels() {
        XCTAssertEqual(Level.allCases.map { allowed($0) }, [15, 10, 8, 6])
        for level in Level.allCases {
            XCTAssertGreaterThan(allowed(level, camera: true), allowed(level))  // it does not see every step
            XCTAssertLessThan(allowed(level, toll: 1.25), allowed(level))  // a finale
            XCTAssertGreaterThan(allowed(level, toll: 0.5), allowed(level))  // the very first song
        }
    }
    func testGoodStepsFillTheEnergyAndStraysDrainALittle() {
        let (r, _) = round(many(12))
        run(r, 0, 0.8)
        XCTAssertEqual(r.energy, 0.9, accuracy: 1e-9)
        r.update(1)
        r.press(.left, at: 1)
        XCTAssertEqual(r.energy, 0.925, accuracy: 1e-9)
        r.press(.left, at: 1.2)
        XCTAssertEqual(r.energy, 0.895, accuracy: 1e-9)
        for n in r.chart.notes.dropFirst(2) {
            r.update(n.time)
            r.press(n.foot, at: n.time)
        }
        XCTAssertEqual(r.energy, 1)
    }
    func testFreezeAndShuffleCostEnergyToo() {
        let (moved, _) = round([Note(time: 9, foot: .left)], zones: [Zone(kind: .freeze, from: 1, to: 3)])
        run(moved, 0, 2)
        moved.press(.left, at: 2)
        moved.press(.right, at: 2.2)
        XCTAssertEqual(moved.energy, 0.9, accuracy: 1e-9)
        let (slow, _) = round([Note(time: 9, foot: .left)], zones: [Zone(kind: .shuffle, from: 1, to: 3)])
        run(slow, 0, 4)
        XCTAssertEqual(slow.energy, 0.95, accuracy: 1e-9)
    }
    func testALostRoundStandsStillUntilItIsRevived() {
        let (r, log) = round(many(40), level: .expert)
        run(r, 0, 10)
        let missed = r.counts[3], next = r.tiles.first { !$0.done }!.note
        XCTAssertEqual(missed, 6)
        XCTAssertFalse(r.press(next.foot, at: next.time))
        run(r, 10, 15)
        XCTAssertEqual(r.counts[3], missed)
        r.revive()
        XCTAssertFalse(r.failed)
        XCTAssertEqual(r.energy, 1)
        XCTAssertEqual(r.continued, 1)
        r.update(next.time - 0.5)
        r.update(next.time)
        XCTAssertTrue(r.press(next.foot, at: next.time))
        XCTAssertEqual(r.counts, [1, 0, 0, 6])
        run(r, next.time, 20)
        XCTAssertTrue(r.failed)  // it can be lost again
        XCTAssertEqual(log().filter { $0 == "failed" }.count, 2)
    }
    func testAPauseDoesNotBreakAHold() {
        let (r, log) = round([Note(time: 1, foot: .right, length: 2), Note(time: 4, foot: .left)])
        r.update(1)
        r.press(.right, at: 1)
        run(r, 1, 2, down: [false, true])
        r.rest()
        run(r, 0.8, 3.5)
        XCTAssertFalse(log().contains { $0.hasPrefix("letGo") })
        XCTAssertEqual(r.energy, 1)
    }

    /// A camera player whose pictures come 90 ms late, which the game does not know.
    func testLearnsTheDelayOfTheCamera() {
        let notes = (2...61).map { Note(time: Double($0) * 0.6, foot: $0 % 2 == 0 ? .left : .right) }
        let (r, _) = round(notes, camera: true)
        let timing = Timing(0)
        var t = 0.0
        while t < 38 {
            r.update(t, grace: 0.12)
            var feet = [Motion.Foot(), Motion.Foot()]
            for n in notes {  // sets off 220 ms before the beat and lands on it
                let up = n.time - 0.22 + 0.09, land = n.time + 0.09, i = n.foot.rawValue
                if t >= up, t < land {
                    feet[i].moving = true
                    feet[i].level = 9
                    feet[i].began = up * 1000
                    feet[i].started = t - up < 1.0 / 60
                    feet[i].fresh = true
                }
                if t >= land, t - land < 1.0 / 60 { feet[i].landed = land * 1000 }
                feet[i].seen = t * 1000
            }
            r.track(feet, heard: { $0 / 1000 }, timing: timing)
            t += 1.0 / 60
        }
        XCTAssertEqual(timing.offset, 0.09, accuracy: 0.03)
        XCTAssertEqual(r.counts[3], 0)
        XCTAssertGreaterThan(r.accuracy, 0.9)
    }
}
