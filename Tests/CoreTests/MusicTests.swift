import XCTest
@testable import StepCore

/// A little song: kick on every beat, snare on two and four, hats between,
/// a bass line that changes with the bars, and a quiet part in the middle.
func song(bpm: Double, seconds: Double = 70, from start: Double = 0.4) -> [Float] {
    let rate = Analysis.rate, beat = 60 / bpm
    var out = [Float](repeating: 0, count: Int(seconds * rate)), dice = Dice("noise")
    let noise = (0..<8192).map { _ in Float(dice.roll() * 2 - 1) }
    func add(_ time: Double, _ length: Double, _ sound: (Double, Int) -> Double) {
        let from = Int(time * rate)
        for i in 0..<Int(length * rate) where from + i < out.count { out[from + i] += Float(sound(Double(i) / rate, i)) }
    }
    var n = 0, time = start
    while time < seconds - 1 {
        let quiet = (24..<40).contains(n)
        if !quiet { add(time, 0.18) { t, _ in 0.8 * exp(-t * 22) * sin(2 * .pi * (48 * t + 9 * (1 - exp(-t * 35)))) } }
        if !quiet, n % 2 == 1 { add(time, 0.14) { t, i in 0.35 * exp(-t * 26) * Double(noise[i % 8192]) } }
        add(time + beat / 2, 0.04) { t, i in (quiet ? 0.05 : 0.13) * exp(-t * 90) * Double(noise[(i * 3 + n) % 8192]) }
        let tone = [55.0, 65.4, 49.0, 73.4][(n / 4) % 4]
        add(time, beat * 0.9) { t, _ in 0.16 * exp(-t * 3) * (sin(2 * .pi * tone * 2 * t) + 0.5 * sin(2 * .pi * tone * 4 * t)) }
        n += 1
        time += beat
    }
    return out
}

final class MusicTests: XCTestCase {
    func testFindsTheBeatToAFewMilliseconds() throws {
        for bpm in [92.0, 110, 124, 140] {
            let a = try Analysis(samples: song(bpm: bpm)), beat = 60 / bpm
            XCTAssertEqual(a.bpm, bpm, accuracy: 0.5, "tempo")
            let inside = a.beats.filter { $0 > 2 && $0 < 66 }
            XCTAssertGreaterThan(inside.count, 90)
            let off = inside.map { b -> Double in
                let n = (b - 0.4) / beat
                return abs(n - n.rounded()) * beat
            }.sorted()
            XCTAssertLessThan(off[off.count / 2], 0.012, "\(bpm) BPM, middle")
            XCTAssertLessThan(off[off.count * 95 / 100], 0.025, "\(bpm) BPM, worst")
        }
    }
    func testRefusesSilenceAndTinyFiles() {
        XCTAssertThrowsError(try Analysis(samples: [Float](repeating: 0, count: 22050 * 40)))
        XCTAssertThrowsError(try Analysis(samples: song(bpm: 120, seconds: 3)))
    }
    func testSurvivesSaving() throws {
        let a = try Analysis(samples: song(bpm: 120, seconds: 30)), e = PropertyListEncoder()
        e.outputFormat = .binary
        XCTAssertEqual(try PropertyListDecoder().decode(Analysis.self, from: e.encode(a)), a)
    }
}

final class ChartTests: XCTestCase {
    private static let music = try! Analysis(samples: song(bpm: 124, seconds: 150))

    /// What feet can do: no foot twice within a blink, none during its own hold,
    /// nothing inside a zone.
    func testEveryChartCanBePlayed() {
        for level in Level.allCases {
            for seed in 0..<12 {
                let c = Choreographer.chart(for: Self.music, level: level, seed: "song \(seed)")
                XCTAssertGreaterThan(c.notes.count, 40, "\(level) \(seed)")
                var free = [-1.0, -1.0]
                for (i, n) in c.notes.enumerated() {
                    XCTAssertGreaterThan(n.time - free[n.foot.rawValue], 0.16, "\(level) \(seed) note \(i)")
                    free[n.foot.rawValue] = n.end
                    if i > 0 { XCTAssertGreaterThanOrEqual(n.time, c.notes[i - 1].time) }
                    XCTAssertFalse(c.zones.contains { n.time > $0.from && n.time < $0.to - 0.05 }, "a step inside a zone")
                }
                for (a, b) in zip(c.zones, c.zones.dropFirst()) { XCTAssertLessThan(a.to, b.from) }
            }
        }
    }
    func testIsNotJustLeftRightLeftRight() {
        for level in [Level.normal, .hard, .expert] {
            let c = Choreographer.chart(for: Self.music, level: level, seed: "variety")
            XCTAssertGreaterThan(c.notes.filter(\.isHold).count, 4, "\(level) holds")
            XCTAssertGreaterThan(c.notes.filter(\.pair).count, 6, "\(level) both feet")
            XCTAssertTrue(c.notes.contains { h in h.isHold && c.notes.contains { $0.foot != h.foot && $0.time > h.time + 0.1 && $0.time < h.end - 0.1 } }, "\(level) steps during a hold")
            let singles = c.notes.filter { !$0.pair }
            let same = zip(singles, singles.dropFirst()).filter { $0.foot == $1.foot }.count
            XCTAssertGreaterThan(Double(same) / Double(singles.count), 0.08, "\(level) same foot twice")
            var run = 1, longest = 1
            for (a, b) in zip(singles, singles.dropFirst()) {
                run = a.foot != b.foot && !a.isHold && !b.isHold ? run + 1 : 1
                longest = max(longest, run)
            }
            XCTAssertLessThan(longest, 24, "\(level) alternates too long")
        }
    }
    func testHarderLevelsHaveMoreSteps() {
        let counts = Level.allCases.map { Choreographer.chart(for: Self.music, level: $0, seed: "x").notes.count }
        XCTAssertEqual(counts, counts.sorted())
        XCTAssertGreaterThan(counts[3], counts[0] * 3 / 2)
    }
    func testTheSameSongAlwaysGetsTheSameSteps() {
        XCTAssertEqual(Choreographer.chart(for: Self.music, level: .hard, seed: "a").notes, Choreographer.chart(for: Self.music, level: .hard, seed: "a").notes)
    }
}
